// AzureSyncService.swift
// Zero-Knowledge E2EE cloud sync with offline queue via NWPathMonitor.

import Foundation
import Network
import Observation
import SwiftData

@MainActor
@Observable
final class AzureSyncService {
    static let shared = AzureSyncService()

    var isOnline = true
    var isSyncing = false
    var isKeyUnlocked: Bool = CryptoService.hasMasterKey()
    var lastSyncError: String?

    private let monitor = NWPathMonitor()
    private var modelContext: ModelContext?

    private init() {
        startNetworkMonitor()
    }

    func attachModelContext(_ context: ModelContext) {
        self.modelContext = context
        if isOnline && isKeyUnlocked {
            Task { await syncAllPending(context: context) }
        }
    }

    // MARK: - Key Setup / Unlock

    func setupOrUnlockKey(accountId: String, pin: String) async throws {
        let cleanAccount = accountId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanAccount.isEmpty else {
            throw NSError(domain: "Vinxa", code: 30, userInfo: [NSLocalizedDescriptionKey: "Account ID is required."])
        }
        guard !pin.isEmpty else {
            throw CryptoServiceError.invalidPIN
        }

        AppSettings.shared.azureAccountId = cleanAccount
        lastSyncError = nil

        guard let getURL = apiURL("/api/keys?accountId=\(cleanAccount.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cleanAccount)") else {
            throw URLError(.badURL)
        }

        let (data, response) = try await URLSession.shared.data(from: getURL)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 500

        if statusCode == 200 {
            let bundle = try JSONDecoder().decode(WrappedKeyBundle.self, from: data)
            _ = try CryptoService.unwrapMasterKey(
                pin: pin,
                salt: bundle.salt,
                wrappedKey: bundle.wrappedKey,
                nonce: bundle.nonce,
                tag: bundle.tag
            )
            isKeyUnlocked = true
        } else if statusCode == 404 {
            // New account: generate/wrap MasterKey locally and upload wrapped bundle.
            let bundle = try CryptoService.wrapMasterKey(pin: pin)
            guard let postURL = apiURL("/api/keys") else { throw URLError(.badURL) }

            var req = URLRequest(url: postURL)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let body: [String: String] = [
                "accountId": cleanAccount,
                "salt": bundle.salt,
                "wrappedKey": bundle.wrappedKey,
                "nonce": bundle.nonce,
                "tag": bundle.tag,
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (_, postResp) = try await URLSession.shared.data(for: req)
            guard let http = postResp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            isKeyUnlocked = true
        } else {
            throw URLError(.badServerResponse)
        }

        if let modelContext {
            await syncAllPending(context: modelContext)
        }
    }

    // MARK: - Sync Sessions

    func syncAllPending(context: ModelContext) async {
        guard isOnline, isKeyUnlocked, !isSyncing else { return }
        let accountId = AppSettings.shared.azureAccountId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !accountId.isEmpty else { return }

        isSyncing = true
        defer { isSyncing = false }

        do {
            let descriptor = FetchDescriptor<Session>(
                sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
            )
            let sessions = try context.fetch(descriptor)
            for session in sessions where session.syncStatus == .pending || session.syncStatus == .failed {
                await syncSession(session, context: context)
            }
        } catch {
            lastSyncError = error.localizedDescription
        }
    }

    func syncSession(_ session: Session, context: ModelContext) async {
        let accountId = AppSettings.shared.azureAccountId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !accountId.isEmpty, isKeyUnlocked else { return }

        guard isOnline else {
            session.syncStatus = .pending
            try? context.save()
            return
        }

        session.syncStatus = .syncing
        lastSyncError = nil

        do {
            let payloadModel = EncryptedSessionDocument(
                title: session.title,
                createdAt: ISO8601DateFormatter().string(from: session.createdAt),
                duration: session.duration,
                summaryText: session.summaryText,
                decisions: session.decisions,
                actionItems: session.actionItems,
                lines: session.lines,
                censorModeRaw: session.censorModeRaw
            )

            let jsonData = try JSONEncoder().encode(payloadModel)
            let encrypted = try CryptoService.encryptData(jsonData)

            let hasAudio = session.audioFileURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false

            guard let url = apiURL("/api/sessions") else { throw URLError(.badURL) }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")

            let body: [String: Any] = [
                "accountId": accountId,
                "sessionId": session.id.uuidString,
                "createdAt": ISO8601DateFormatter().string(from: session.createdAt),
                "duration": session.duration,
                "nonce": encrypted.nonce,
                "ciphertext": encrypted.ciphertext,
                "tag": encrypted.tag,
                "hasAudio": hasAudio,
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (respData, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }

            if hasAudio,
               let audioURL = session.audioFileURL,
               let uploadInfo = try? JSONDecoder().decode(SessionUploadResponse.self, from: respData),
               let sasString = uploadInfo.audioUploadUrl,
               let sasURL = URL(string: sasString) {
                let rawAudio = try Data(contentsOf: audioURL)
                let encryptedAudio = try CryptoService.encryptBlob(rawAudio)

                var putReq = URLRequest(url: sasURL)
                putReq.httpMethod = "PUT"
                putReq.setValue("BlockBlob", forHTTPHeaderField: "x-ms-blob-type")
                putReq.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
                putReq.httpBody = encryptedAudio

                let (_, putResp) = try await URLSession.shared.data(for: putReq)
                guard let putHttp = putResp as? HTTPURLResponse, (200..<300).contains(putHttp.statusCode) else {
                    throw URLError(.cannotWriteToFile)
                }
            }

            session.syncStatus = .synced
            session.syncedAt = Date()
            try? context.save()
        } catch {
            session.syncStatus = .failed
            lastSyncError = error.localizedDescription
            try? context.save()
        }
    }

    func deleteRemoteSession(sessionId: UUID) async {
        let accountId = AppSettings.shared.azureAccountId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !accountId.isEmpty, isOnline else { return }

        let encodedAccount = accountId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? accountId
        guard let url = apiURL("/api/sessions/\(sessionId.uuidString)?accountId=\(encodedAccount)") else { return }

        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        _ = try? await URLSession.shared.data(for: req)
    }

    // MARK: - Network Monitor & Helpers

    private func startNetworkMonitor() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor [weak self] in
                guard let self else { return }
                let becameOnline = !self.isOnline && online
                self.isOnline = online
                if becameOnline, let ctx = self.modelContext {
                    await self.syncAllPending(context: ctx)
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "vinxa.network.monitor"))
    }

    private func apiURL(_ path: String) -> URL? {
        let base = AppSettings.shared.azureSyncBaseURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: "\(base)\(path)")
    }

    private struct EncryptedSessionDocument: Codable {
        let title: String
        let createdAt: String
        let duration: TimeInterval
        let summaryText: String?
        let decisions: [String]
        let actionItems: [String]
        let lines: [TranscriptLine]
        let censorModeRaw: String?
    }

    private struct SessionUploadResponse: Decodable {
        let ok: Bool
        let sessionId: String
        let audioUploadUrl: String?
    }
}

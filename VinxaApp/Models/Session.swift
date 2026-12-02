// Session.swift
// SwiftData model that persists one recording session.
// Phase 2 adds: summaryText, decisionsJSON, actionItemsJSON.

import Foundation
import SwiftData

nonisolated enum SyncStatus: String, Codable, Sendable {
    case pending
    case syncing
    case synced
    case failed

    var label: String {
        switch self {
        case .pending: return "Offline • Queued"
        case .syncing: return "Syncing…"
        case .synced:  return "Synced"
        case .failed:  return "Sync Failed"
        }
    }
}

@Model
final class Session {
    var id: UUID
    var title: String
    var createdAt: Date
    var duration: TimeInterval

    /// Transcript lines stored as a JSON blob.
    @Attribute(.externalStorage) var linesData: Data

    // ── Phase 2: AI summary fields ────────────────────────────────────────────
    var summaryText: String?
    /// JSON-encoded [String] of decisions.
    var decisionsJSON: String?
    /// JSON-encoded [String] of action items.
    var actionItemsJSON: String?
    /// Per-recording Clean Mode preference ("off", "masked", "redacted").
    var censorModeRaw: String?

    // ── Phase 3: Azure E2EE Sync & Audio Persistence ──────────────────────────
    var audioFileName: String?
    var syncStatusRaw: String?
    var syncedAt: Date?

    init(
        id: UUID = UUID(),
        title: String = "",
        createdAt: Date = Date(),
        duration: TimeInterval = 0,
        lines: [TranscriptLine] = [],
        censorModeRaw: String? = nil,
        audioFileName: String? = nil,
        syncStatusRaw: String? = SyncStatus.pending.rawValue
    ) {
        self.id = id
        self.title = title.isEmpty ? Session.defaultTitle(for: createdAt) : title
        self.createdAt = createdAt
        self.duration = duration
        self.linesData = (try? JSONEncoder().encode(lines)) ?? Data()
        self.censorModeRaw = censorModeRaw
        self.audioFileName = audioFileName
        self.syncStatusRaw = syncStatusRaw
    }

    var censorMode: CensorMode {
        get { CensorMode(rawValue: censorModeRaw ?? "") ?? .masked }
        set { censorModeRaw = newValue.rawValue }
    }

    var syncStatus: SyncStatus {
        get { SyncStatus(rawValue: syncStatusRaw ?? "") ?? .pending }
        set { syncStatusRaw = newValue.rawValue }
    }

    var audioFileURL: URL? {
        guard let audioFileName, !audioFileName.isEmpty else { return nil }
        return Session.recordingsDirectory.appendingPathComponent(audioFileName)
    }

    static var recordingsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("Recordings", isDirectory: true)
    }

    // MARK: - Transcript lines

    var lines: [TranscriptLine] {
        get { (try? JSONDecoder().decode([TranscriptLine].self, from: linesData)) ?? [] }
        set { linesData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    // MARK: - Decisions / action items (computed wrappers over JSON strings)

    var decisions: [String] {
        get { decodeStringArray(decisionsJSON) }
        set { decisionsJSON = encodeStringArray(newValue) }
    }

    var actionItems: [String] {
        get { decodeStringArray(actionItemsJSON) }
        set { actionItemsJSON = encodeStringArray(newValue) }
    }

    // MARK: - Export

    var exportText: String {
        exportText(censorMode: censorMode)
    }

    func exportText(censorMode: CensorMode) -> String {
        var parts: [String] = []
        parts.append("Meeting – \(createdAt.formatted(date: .long, time: .shortened))")
        parts.append("Duration: \(TimeFormat.mmss(duration))")
        parts.append("")

        if let summary = summaryText, !summary.isEmpty {
            parts.append("── Summary ──")
            parts.append(ProfanityFilterService.censor(summary, mode: censorMode).text)
            parts.append("")

            if !decisions.isEmpty {
                parts.append("── Decisions ──")
                decisions.forEach {
                    parts.append("• \(ProfanityFilterService.censor($0, mode: censorMode).text)")
                }
                parts.append("")
            }
            if !actionItems.isEmpty {
                parts.append("── Action Items ──")
                actionItems.forEach {
                    parts.append("☐ \(ProfanityFilterService.censor($0, mode: censorMode).text)")
                }
                parts.append("")
            }
            parts.append("── Transcript ──")
        }

        for line in lines {
            let speakerPrefix = line.speaker.map { "\($0): " } ?? ""
            let cleanLine = ProfanityFilterService.censor(line.text, mode: censorMode).text
            parts.append("[\(TimeFormat.mmss(line.timestamp))] \(speakerPrefix)\(cleanLine)")
        }
        return parts.joined(separator: "\n")
    }

    // MARK: - Helpers

    static func defaultTitle(for date: Date) -> String {
        "Meeting – \(date.formatted(date: .abbreviated, time: .shortened))"
    }

    private func decodeStringArray(_ json: String?) -> [String] {
        guard let json,
              let data = json.data(using: .utf8),
              let arr = try? JSONDecoder().decode([String].self, from: data)
        else { return [] }
        return arr
    }

    private func encodeStringArray(_ arr: [String]) -> String? {
        guard let data = try? JSONEncoder().encode(arr) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

// TeamsBotService.swift
// Manages HTTP & WebSocket communication with the local Mac Vinxa Teams Bot companion server.

import Foundation
import Observation

enum TeamsBotConnectionStatus: Equatable {
    case unknown
    case checking
    case connected
    case offline(String)

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

enum TeamsBotState: String, Equatable {
    case idle
    case joining
    case lobby
    case inCall = "in_call"
    case error

    var label: String {
        switch self {
        case .idle:    return "Idle"
        case .joining: return "Joining…"
        case .lobby:   return "Waiting in Lobby…"
        case .inCall:  return "Listening in Meeting"
        case .error:   return "Bot Error"
        }
    }

    var isActiveSession: Bool {
        self == .joining || self == .lobby || self == .inCall
    }
}

@MainActor
@Observable
final class TeamsBotService {

    // MARK: - Observable State

    var connectionStatus: TeamsBotConnectionStatus = .unknown
    var botState: TeamsBotState = .idle
    var liveLines: [TranscriptLine] = []
    var elapsed: TimeInterval = 0
    var errorMessage: String?

    // MARK: - Private

    private var webSocketTask: URLSessionWebSocketTask?
    private var timer: Timer?
    private var sessionStartDate: Date?

    // MARK: - Health Check

    func checkHealth() async {
        connectionStatus = .checking
        errorMessage = nil

        guard let url = endpointURL("/health") else {
            connectionStatus = .offline("Invalid server URL")
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 5

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                connectionStatus = .offline("Server returned an error")
                return
            }
            if let decoded = try? JSONDecoder().decode(HealthResponse.self, from: data),
               let state = TeamsBotState(rawValue: decoded.botState) {
                botState = state
                if state.isActiveSession && webSocketTask == nil {
                    connectWebSocket()
                    if sessionStartDate == nil {
                        sessionStartDate = Date()
                    }
                    startElapsedTimer()
                }
            }
            connectionStatus = .connected
        } catch {
            connectionStatus = .offline(error.localizedDescription)
        }
    }

    // MARK: - Join & Leave

    func joinMeeting(meetingURL: String, botName: String) async {
        let trimmedURL = meetingURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty else {
            errorMessage = "Please paste a Microsoft Teams or Google Meet URL."
            return
        }
        guard let url = endpointURL("/join") else {
            errorMessage = "Invalid Mac server URL."
            return
        }

        errorMessage = nil
        liveLines = []
        elapsed = 0
        sessionStartDate = nil
        botState = .joining

        connectWebSocket()

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 15

        let body: [String: String] = [
            "url": trimmedURL,
            "botName": botName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Vinxa AI NoteTaker"
                : botName.trimmingCharacters(in: .whitespacesAndNewlines)
        ]

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            connectionStatus = .connected
        } catch {
            botState = .error
            errorMessage = "Failed to send bot: \(error.localizedDescription)"
            stopElapsedTimer()
            disconnectWebSocket()
        }
    }

    func leaveMeeting() async {
        stopElapsedTimer()
        disconnectWebSocket()

        if let url = endpointURL("/leave") {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 10
            _ = try? await URLSession.shared.data(for: request)
        }

        botState = .idle
    }

    // MARK: - WebSocket Streaming

    private func connectWebSocket() {
        disconnectWebSocket()
        guard let wsURL = webSocketURL("/ws/transcript") else { return }

        let task = URLSession.shared.webSocketTask(with: wsURL)
        webSocketTask = task
        task.resume()
        receiveNextMessage()
    }

    private func disconnectWebSocket() {
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
    }

    private func receiveNextMessage() {
        webSocketTask?.receive { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch result {
                case .success(let message):
                    if case .string(let text) = message {
                        self.handleSocketPayload(text)
                    }
                    self.receiveNextMessage()

                case .failure(let error):
                    if self.botState.isActiveSession {
                        self.errorMessage = "Stream disconnected: \(error.localizedDescription)"
                    }
                }
            }
        }
    }

    private func handleSocketPayload(_ raw: String) {
        guard let data = raw.data(using: .utf8),
              let event = try? JSONDecoder().decode(SocketEvent.self, from: data) else {
            return
        }

        switch event.type {
        case "status":
            if let rawState = event.botState, let next = TeamsBotState(rawValue: rawState) {
                botState = next
                if next == .inCall {
                    if sessionStartDate == nil {
                        sessionStartDate = Date()
                        elapsed = 0
                        startElapsedTimer()
                    }
                } else if next == .error || next == .idle {
                    stopElapsedTimer()
                    if next == .error, let detail = event.detail {
                        errorMessage = detail
                    }
                }
            }

        case "transcript":
            guard let text = event.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else { return }
            let line = TranscriptLine(
                timestamp: event.timestamp ?? elapsed,
                text: text,
                speaker: event.speaker ?? "Teams Audio"
            )
            liveLines.append(line)

        default:
            break
        }
    }

    // MARK: - Helpers

    private func startElapsedTimer() {
        stopElapsedTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let start = self.sessionStartDate else { return }
                self.elapsed = Date().timeIntervalSince(start)
            }
        }
    }

    private func stopElapsedTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func endpointURL(_ path: String) -> URL? {
        let base = AppSettings.shared.teamsBotServerURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: "\(base)\(path)")
    }

    private func webSocketURL(_ path: String) -> URL? {
        let base = AppSettings.shared.teamsBotServerURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let wsBase: String
        if base.hasPrefix("https://") {
            wsBase = "wss://" + base.dropFirst("https://".count)
        } else if base.hasPrefix("http://") {
            wsBase = "ws://" + base.dropFirst("http://".count)
        } else {
            wsBase = "ws://" + base
        }
        return URL(string: "\(wsBase)\(path)")
    }

    // MARK: - Wire Payloads

    private struct HealthResponse: Decodable {
        let status: String
        let botState: String
    }

    private struct SocketEvent: Decodable {
        let type: String
        let botState: String?
        let detail: String?
        let timestamp: TimeInterval?
        let speaker: String?
        let text: String?
    }
}

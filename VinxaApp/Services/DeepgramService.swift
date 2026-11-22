// DeepgramService.swift
// Real-time streaming transcription with speaker diarization via Deepgram WebSocket API.
// Sends 16 kHz / 16-bit PCM audio frames; receives word-level JSON with speaker labels.
//
// Usage:
//   let dg = DeepgramService()
//   dg.onUpdate = { lines, liveText in ... }
//   try await dg.connect()
//   dg.send(pcmBuffer)   // call from AVAudioEngine tap
//   await dg.disconnect()

import AVFoundation
import Foundation

@MainActor
final class DeepgramService: NSObject {

    // MARK: - Callbacks (set before connect)

    /// Called on the main actor whenever the transcript updates.
    var onUpdate: (([TranscriptLine], String) -> Void)?
    /// Called when the WebSocket closes unexpectedly.
    var onError: ((String) -> Void)?

    // MARK: - Private state

    private var webSocketTask: URLSessionWebSocketTask?
    private var urlSession: URLSession?
    private var audioConverter: AVAudioConverter?
    private var outputFormat: AVAudioFormat?

    /// Lines committed from finalized Deepgram results.
    private var committedLines: [TranscriptLine] = []
    private var keepAliveTimer: Timer?

    // MARK: - Connect

    func connect() async throws {
        committedLines = []

        var components = URLComponents()
        components.scheme = "wss"
        components.host   = "api.deepgram.com"
        components.path   = "/v1/listen"
        components.queryItems = [
            URLQueryItem(name: "model",           value: "nova-2"),
            URLQueryItem(name: "language",        value: "en-US"),
            URLQueryItem(name: "punctuate",       value: "true"),
            URLQueryItem(name: "diarize",         value: "true"),
            URLQueryItem(name: "interim_results", value: "true"),
            URLQueryItem(name: "smart_format",    value: "true"),
            URLQueryItem(name: "encoding",        value: "linear16"),
            URLQueryItem(name: "sample_rate",     value: "16000"),
            URLQueryItem(name: "channels",        value: "1"),
            URLQueryItem(name: "endpointing",     value: "500"),
        ]

        guard let url = components.url else {
            throw NSError(domain: "Vinxa", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Bad Deepgram URL"])
        }

        var request = URLRequest(url: url)
        request.setValue("Token \(APIKeys.deepgram)", forHTTPHeaderField: "Authorization")

        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        self.urlSession = session
        let task = session.webSocketTask(with: request)
        self.webSocketTask = task
        task.resume()

        // Start the recursive receive loop
        receiveNextMessage()

        // Keep-alive every 8 s (Deepgram closes idle connections after 10 s)
        keepAliveTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { [weak self] _ in
            Task { [weak self] in await self?.sendKeepAlive() }
        }
    }

    // MARK: - Disconnect

    func disconnect() async {
        keepAliveTimer?.invalidate()
        keepAliveTimer = nil
        // Send graceful close
        try? await webSocketTask?.send(.string(#"{"type":"CloseStream"}"#))
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        urlSession?.invalidateAndCancel()
        urlSession = nil
        audioConverter = nil
        outputFormat = nil
        committedLines = []
    }

    // MARK: - Send audio buffer

    /// Call from AVAudioEngine tap (may be called on a non-main thread).
    nonisolated func send(_ buffer: AVAudioPCMBuffer) {
        Task { await self.sendBuffer(buffer) }
    }

    private func sendBuffer(_ buffer: AVAudioPCMBuffer) async {
        guard let pcmData = convertToLinear16(buffer),
              !pcmData.isEmpty,
              let task = webSocketTask
        else { return }
        try? await task.send(.data(pcmData))
    }

    // MARK: - Audio conversion (device format → 16 kHz Int16 mono)

    private func convertToLinear16(_ buffer: AVAudioPCMBuffer) -> Data? {
        if audioConverter == nil {
            guard let outFmt = AVAudioFormat(
                commonFormat: .pcmFormatInt16,
                sampleRate: 16_000,
                channels: 1,
                interleaved: true
            ) else { return nil }
            self.outputFormat = outFmt
            self.audioConverter = AVAudioConverter(from: buffer.format, to: outFmt)
        }
        guard let converter = audioConverter, let outFmt = outputFormat else { return nil }

        let ratio = outFmt.sampleRate / buffer.format.sampleRate
        let outCapacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio + 1)
        guard let outBuf = AVAudioPCMBuffer(pcmFormat: outFmt, frameCapacity: outCapacity)
        else { return nil }

        var inputGiven = false
        var convError: NSError?
        converter.convert(to: outBuf, error: &convError) { _, outStatus in
            guard !inputGiven else { outStatus.pointee = .noDataNow; return nil }
            outStatus.pointee = .haveData
            inputGiven = true
            return buffer
        }
        guard convError == nil, let ch = outBuf.int16ChannelData else { return nil }
        return Data(bytes: ch[0], count: Int(outBuf.frameLength) * 2)
    }

    // MARK: - Receive loop

    private func receiveNextMessage() {
        webSocketTask?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let message):
                // Both the message handling and the next receive call must
                // happen on @MainActor — wrap together in one Task so the
                // compiler can verify the actor hop.
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.handleMessage(message)
                    self.receiveNextMessage()
                }
            case .failure(let error):
                Task { @MainActor [weak self] in
                    self?.onError?("Deepgram connection error: \(error.localizedDescription)")
                }
            }
        }
    }

    private func handleMessage(_ message: URLSessionWebSocketTask.Message) {
        guard case .string(let text) = message,
              let data = text.data(using: .utf8),
              let response = try? JSONDecoder().decode(DeepgramResponse.self, from: data),
              response.type == "Results",
              let alt = response.channel?.alternatives.first
        else { return }

        let liveText = alt.transcript

        if response.isFinal == true {
            // Commit finalized words into TranscriptLines
            let newLines = buildLines(from: alt.words ?? [], startOffset: response.start ?? 0)
            committedLines.append(contentsOf: newLines)
            onUpdate?(committedLines, "")
        } else {
            // Interim result — just update live text
            onUpdate?(committedLines, liveText)
        }
    }

    // MARK: - Build TranscriptLines from words

    /// Groups word-level tokens into lines, splitting on speaker change or gap > 1.2 s.
    private func buildLines(from words: [DeepgramWord], startOffset: Double) -> [TranscriptLine] {
        guard !words.isEmpty else { return [] }

        var result: [TranscriptLine] = []
        var lineWords: [String] = []
        var lineTimestamp: TimeInterval = words[0].start
        var lineSpeaker: Int? = words[0].speaker
        var prevEnd: Double = words[0].end

        for word in words {
            let gap = word.start - prevEnd
            let speakerChanged = word.speaker != nil && word.speaker != lineSpeaker
            if !lineWords.isEmpty && (gap > 1.2 || speakerChanged) {
                result.append(makeLine(
                    words: lineWords,
                    timestamp: lineTimestamp,
                    speaker: lineSpeaker
                ))
                lineWords = []
                lineTimestamp = word.start
                lineSpeaker = word.speaker
            }
            lineWords.append(word.punctuatedWord ?? word.word)
            prevEnd = word.end
            if lineSpeaker == nil { lineSpeaker = word.speaker }
        }
        if !lineWords.isEmpty {
            result.append(makeLine(words: lineWords, timestamp: lineTimestamp, speaker: lineSpeaker))
        }
        return result
    }

    private func makeLine(words: [String], timestamp: TimeInterval, speaker: Int?) -> TranscriptLine {
        let label = speaker.map { "Speaker \($0 + 1)" }
        return TranscriptLine(timestamp: timestamp, text: words.joined(separator: " "), speaker: label)
    }

    // MARK: - Keep-alive

    private func sendKeepAlive() async {
        try? await webSocketTask?.send(.string(#"{"type":"KeepAlive"}"#))
    }
}

// MARK: - URLSessionWebSocketDelegate

extension DeepgramService: URLSessionWebSocketDelegate {
    nonisolated func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didOpenWithProtocol protocol: String?
    ) {
        // Connection established
    }

    nonisolated func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        // Connection closed
    }
}

// MARK: - Codable models

private struct DeepgramResponse: Codable {
    let type: String?
    let isFinal: Bool?
    let speechFinal: Bool?
    let start: Double?
    let channel: DeepgramChannel?

    enum CodingKeys: String, CodingKey {
        case type
        case isFinal = "is_final"
        case speechFinal = "speech_final"
        case start, channel
    }
}

private struct DeepgramChannel: Codable {
    let alternatives: [DeepgramAlternative]
}

private struct DeepgramAlternative: Codable {
    let transcript: String
    let words: [DeepgramWord]?
}

private struct DeepgramWord: Codable {
    let word: String
    let start: Double
    let end: Double
    let confidence: Double?
    let speaker: Int?
    let punctuatedWord: String?

    enum CodingKeys: String, CodingKey {
        case word, start, end, confidence, speaker
        case punctuatedWord = "punctuated_word"
    }
}

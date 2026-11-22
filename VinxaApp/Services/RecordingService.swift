// RecordingService.swift
// Phase 2: replaced SFSpeechRecognizer with DeepgramService for real-time
// streaming transcription with speaker diarization.
// AVAudioEngine stays; audio buffers now go to the Deepgram WebSocket instead.

import AVFoundation
import Observation
import UIKit

@MainActor
@Observable
final class RecordingService {

    // MARK: - Published state (observed by RecordingView / HomeView)

    var isRecording  = false
    var elapsed: TimeInterval = 0
    var lines: [TranscriptLine] = []
    var liveText: String = ""
    var permissionError: String? = nil
    var recordingError: String? = nil
    /// True while the Deepgram WebSocket is being established.
    var isConnecting = false

    // MARK: - Private

    private let engine = AVAudioEngine()
    private let deepgram = DeepgramService()

    private var startDate: Date?
    private var timer: Timer?

    // MARK: - Permissions

    func requestPermissionsIfNeeded() async {
        let micGranted: Bool
        if #available(iOS 17.0, *) {
            micGranted = await AVAudioApplication.requestRecordPermission()
        } else {
            micGranted = await withCheckedContinuation { cont in
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    cont.resume(returning: granted)
                }
            }
        }
        guard micGranted else {
            permissionError = "Microphone access is required. Please enable it in Settings → Privacy & Security → Microphone."
            return
        }
        permissionError = nil
    }

    var permissionsGranted: Bool { permissionError == nil }

    // MARK: - Start

    func start() {
        guard !isRecording else { return }
        recordingError = nil

        lines = []
        liveText = ""
        elapsed = 0
        startDate = Date()

        // Wire Deepgram callbacks → our published state
        deepgram.onUpdate = { [weak self] newLines, live in
            self?.lines = newLines
            self?.liveText = live
        }
        deepgram.onError = { [weak self] msg in
            self?.recordingError = msg
        }

        do {
            try configureAudioSession()
            try installEngineTap()
            engine.prepare()
            try engine.start()
        } catch {
            recordingError = "Audio engine error: \(error.localizedDescription)"
            return
        }

        UIApplication.shared.isIdleTimerDisabled = true

        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                self.elapsed = Date().timeIntervalSince(self.startDate ?? Date())
            }
        }

        isRecording = true
        isConnecting = true
        Haptics.recordStart()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )

        // Connect WebSocket (async — audio buffering starts immediately)
        Task {
            do {
                try await deepgram.connect()
                isConnecting = false
            } catch {
                recordingError = "Could not connect to Deepgram: \(error.localizedDescription)"
                isConnecting = false
            }
        }
    }

    // MARK: - Stop

    @discardableResult
    func stop() -> (lines: [TranscriptLine], duration: TimeInterval) {
        guard isRecording else { return (lines, elapsed) }

        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        timer?.invalidate()
        timer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        Task { await deepgram.disconnect() }

        isRecording = false
        isConnecting = false
        UIApplication.shared.isIdleTimerDisabled = false
        Haptics.recordStop()

        NotificationCenter.default.removeObserver(
            self,
            name: AVAudioSession.interruptionNotification,
            object: nil
        )

        let finalLines = lines
        liveText = ""
        return (finalLines, elapsed)
    }

    // MARK: - Private helpers

    private func configureAudioSession() throws {
        // AVAudioSession.setActive must not be called on the main thread.
        // Dispatch synchronously to a background queue to satisfy the requirement.
        var thrownError: Error?
        let sema = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.record, mode: .measurement, options: .duckOthers)
                try session.setActive(true, options: .notifyOthersOnDeactivation)
            } catch {
                thrownError = error
            }
            sema.signal()
        }
        sema.wait()
        if let thrownError { throw thrownError }
    }

    private func installEngineTap() throws {
        engine.inputNode.removeTap(onBus: 0)
        let format = engine.inputNode.outputFormat(forBus: 0)
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            self?.deepgram.send(buffer)
        }
    }

    @objc private func handleInterruption(_ notification: Notification) {
        guard
            let info = notification.userInfo,
            let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: typeValue),
            type == .began
        else { return }
        Task { @MainActor [weak self] in self?.stop() }
    }
}

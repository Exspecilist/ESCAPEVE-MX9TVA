// RecordingService.swift
// Background-safe audio recording with AVAudioEngine + DeepgramService,
// interruption/route-change handling, and Live Activity lifecycle management.

import ActivityKit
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
    /// True when iOS interrupted the audio session (e.g. phone call).
    var isPausedByInterruption = false

    // MARK: - Private

    private var engine: AVAudioEngine?
    private let deepgram = DeepgramService()
    private var audioFile: AVAudioFile?
    private(set) var currentAudioFileName: String?

    private var startDate: Date?
    private var interruptionPausedDate: Date?
    private var accumulatedBeforeInterruption: TimeInterval = 0
    private var timer: Timer?

    // Live Activity
    private var currentActivity: Activity<RecordingActivityAttributes>?
    private var lastSnippetUpdateDate: Date = .distantPast
    private var lastWaveformUpdateDate: Date = .distantPast
    private var latestWaveformLevels: [Double] = [0.25, 0.45, 0.7, 0.55, 0.8, 0.35]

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
        isPausedByInterruption = false

        lines = []
        liveText = ""
        elapsed = 0
        accumulatedBeforeInterruption = 0
        startDate = Date()

        // Wire Deepgram callbacks → our published state
        deepgram.onUpdate = { [weak self] newLines, live in
            self?.lines = newLines
            self?.liveText = live
            self?.throttledLiveActivitySnippetUpdate()
        }
        deepgram.onError = { [weak self] msg in
            self?.recordingError = msg
        }

        do {
            try configureAudioSession()
            try createAndStartEngine()
        } catch {
            recordingError = "Audio engine error: \(error.localizedDescription)"
            return
        }

        UIApplication.shared.isIdleTimerDisabled = true

        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                guard !self.isPausedByInterruption else { return }
                self.elapsed = self.computeElapsed()
            }
        }

        isRecording = true
        isConnecting = true
        Haptics.recordStart()

        observeAudioNotifications()
        startLiveActivity()
        cleanUpStaleLiveActivities()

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

        tearDownEngine()
        timer?.invalidate()
        timer = nil
        deactivateAudioSession()

        Task { await deepgram.disconnect() }

        isRecording = false
        isConnecting = false
        isPausedByInterruption = false
        UIApplication.shared.isIdleTimerDisabled = false
        Haptics.recordStop()

        removeAudioNotifications()
        endLiveActivity()

        let finalLines = lines
        liveText = ""
        return (finalLines, elapsed)
    }

    /// Returns and clears the last recorded audio filename in `Documents/Recordings/`.
    func consumeRecordedAudioFileName() -> String? {
        let name = currentAudioFileName
        currentAudioFileName = nil
        return name
    }

    // MARK: - Audio Engine Lifecycle

    private func createAndStartEngine() throws {
        let newEngine = AVAudioEngine()
        engine = newEngine

        newEngine.inputNode.removeTap(onBus: 0)
        let format = newEngine.inputNode.outputFormat(forBus: 0)

        // Persist recorded audio to Documents/Recordings/<uuid>.m4a for E2EE Blob upload.
        if audioFile == nil {
            let dir = Session.recordingsDirectory
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let fileName = "\(UUID().uuidString).m4a"
            let fileURL = dir.appendingPathComponent(fileName)
            let aacSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: format.channelCount,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]
            audioFile = try? AVAudioFile(
                forWriting: fileURL,
                settings: aacSettings,
                commonFormat: format.commonFormat,
                interleaved: format.isInterleaved
            )
            if audioFile != nil {
                currentAudioFileName = fileName
            }
        }

        let targetFile = audioFile
        newEngine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            try? targetFile?.write(from: buffer)
            let level = Self.computeNormalizedRMS(from: buffer)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.deepgram.send(buffer)
                self.handleAudioLevel(level)
            }
        }

        newEngine.prepare()
        try newEngine.start()
    }

    private func tearDownEngine() {
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        self.audioFile = nil
    }

    private func restartEngine() {
        do {
            try configureAudioSession()
            try createAndStartEngine()
        } catch {
            recordingError = "Failed to restart audio: \(error.localizedDescription)"
        }
    }

    // MARK: - Audio Session Configuration

    private func configureAudioSession() throws {
        var thrownError: Error?
        let sema = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(
                    .playAndRecord,
                    mode: .spokenAudio,
                    options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers]
                )
                try session.setActive(true, options: .notifyOthersOnDeactivation)
            } catch {
                thrownError = error
            }
            sema.signal()
        }
        sema.wait()
        if let thrownError { throw thrownError }
    }

    private func deactivateAudioSession() {
        DispatchQueue.global(qos: .utility).async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    // MARK: - Elapsed Time (Interruption-Aware)

    private func computeElapsed() -> TimeInterval {
        guard let start = startDate else { return 0 }
        if isPausedByInterruption {
            return accumulatedBeforeInterruption
        }
        return accumulatedBeforeInterruption + Date().timeIntervalSince(
            interruptionPausedDate != nil ? start : start
        )
    }

    // MARK: - Interruption & Route Change Handling

    private func observeAudioNotifications() {
        let nc = NotificationCenter.default
        nc.addObserver(
            self,
            selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
        nc.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: nil
        )
    }

    private func removeAudioNotifications() {
        let nc = NotificationCenter.default
        nc.removeObserver(self, name: AVAudioSession.interruptionNotification, object: nil)
        nc.removeObserver(self, name: AVAudioSession.routeChangeNotification, object: nil)
    }

    @objc private func handleInterruption(_ notification: Notification) {
        guard
            let info = notification.userInfo,
            let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: typeValue)
        else { return }

        Task { @MainActor [weak self] in
            guard let self, self.isRecording else { return }

            switch type {
            case .began:
                // Pause gracefully: preserve transcript, freeze elapsed.
                self.accumulatedBeforeInterruption = self.computeElapsed()
                self.interruptionPausedDate = Date()
                self.isPausedByInterruption = true
                self.tearDownEngine()
                self.updateLiveActivityState()

            case .ended:
                let shouldResume: Bool
                if let optionsValue = info[AVAudioSessionInterruptionOptionKey] as? UInt {
                    shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
                        .contains(.shouldResume)
                } else {
                    shouldResume = true
                }

                if shouldResume {
                    self.interruptionPausedDate = nil
                    self.startDate = Date()
                    self.isPausedByInterruption = false
                    self.restartEngine()
                    self.updateLiveActivityState()
                }

            @unknown default:
                break
            }
        }
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        guard
            let info = notification.userInfo,
            let reasonValue = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
            let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue)
        else { return }

        Task { @MainActor [weak self] in
            guard let self, self.isRecording, !self.isPausedByInterruption else { return }

            switch reason {
            case .oldDeviceUnavailable, .newDeviceAvailable:
                // Audio route changed (e.g. AirPods removed/connected).
                // Restart engine so the tap uses the new hardware format.
                self.tearDownEngine()
                self.restartEngine()

            default:
                break
            }
        }
    }

    // MARK: - Live Activity Lifecycle

    private func startLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let attributes = RecordingActivityAttributes(
            sessionTitle: "Vinxa Recording",
            startDate: startDate ?? Date()
        )
        let initialState = RecordingActivityAttributes.ContentState(
            isRecording: true,
            isInterrupted: false,
            elapsedSeconds: 0,
            latestSpeaker: nil,
            latestSnippet: "Listening on-device..."
        )

        do {
            currentActivity = try Activity.request(
                attributes: attributes,
                content: .init(state: initialState, staleDate: nil),
                pushType: nil
            )
        } catch {
            print("⚠️ Could not start Live Activity: \(error.localizedDescription)")
        }
    }

    private func updateLiveActivityState() {
        guard let activity = currentActivity else { return }

        let snippet: String?
        let speaker: String?
        let activeLive = liveText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !activeLive.isEmpty {
            snippet = activeLive.count > 60 ? "…" + String(activeLive.suffix(58)) : activeLive
            speaker = lines.last?.speaker
        } else if let lastLine = lines.last {
            snippet = lastLine.text.count > 60 ? "…" + String(lastLine.text.suffix(58)) : lastLine.text
            speaker = lastLine.speaker
        } else {
            snippet = isPausedByInterruption ? "Paused — interrupted" : "Listening on-device..."
            speaker = nil
        }

        let state = RecordingActivityAttributes.ContentState(
            isRecording: isRecording && !isPausedByInterruption,
            isInterrupted: isPausedByInterruption,
            elapsedSeconds: Int(elapsed),
            latestSpeaker: speaker,
            latestSnippet: snippet,
            waveformLevels: latestWaveformLevels
        )

        Task {
            await activity.update(.init(state: state, staleDate: nil))
        }
    }

    private func throttledLiveActivitySnippetUpdate() {
        let now = Date()
        guard now.timeIntervalSince(lastSnippetUpdateDate) >= 0.40 else { return }
        lastSnippetUpdateDate = now
        lastWaveformUpdateDate = now
        updateLiveActivityState()
    }

    private func handleAudioLevel(_ level: Double) {
        let now = Date()
        guard now.timeIntervalSince(lastWaveformUpdateDate) >= 0.40 else { return }
        lastWaveformUpdateDate = now

        // Shift bars and shape a symmetric-ish 6-bar curve responsive to current mic RMS.
        var next = Array(latestWaveformLevels.dropFirst())
        next.append(level)
        let weights: [Double] = [0.65, 0.85, 1.0, 0.95, 0.8, 0.6]
        latestWaveformLevels = zip(next, weights).map { bar, w in
            min(1.0, max(0.18, (bar * 0.5 + level * 0.5) * w))
        }
        updateLiveActivityState()
    }

    private nonisolated static func computeNormalizedRMS(from buffer: AVAudioPCMBuffer) -> Double {
        guard let channelData = buffer.floatChannelData?[0] else { return 0.18 }
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return 0.18 }

        var sumSquares: Float = 0
        let strideStep = max(1, frameCount / 256)
        var samples = 0
        var idx = 0
        while idx < frameCount {
            let s = channelData[idx]
            sumSquares += s * s
            samples += 1
            idx += strideStep
        }

        let rms = sqrt(sumSquares / Float(max(1, samples)))
        let db = 20 * log10(max(rms, 1e-6))
        // Map -55 dB ... -10 dB to 0.18 ... 1.0
        let normalized = Double((db + 55.0) / 45.0)
        return min(1.0, max(0.18, normalized))
    }

    private func endLiveActivity() {
        guard let activity = currentActivity else { return }
        let finalState = RecordingActivityAttributes.ContentState(
            isRecording: false,
            isInterrupted: false,
            elapsedSeconds: Int(elapsed),
            latestSpeaker: nil,
            latestSnippet: "Recording ended"
        )
        Task {
            await activity.end(.init(state: finalState, staleDate: nil), dismissalPolicy: .immediate)
        }
        currentActivity = nil
    }

    /// Cleans up any orphaned Live Activities from a previous app launch / crash.
    private func cleanUpStaleLiveActivities() {
        Task {
            for activity in Activity<RecordingActivityAttributes>.activities {
                if activity.id != currentActivity?.id {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
        }
    }
}

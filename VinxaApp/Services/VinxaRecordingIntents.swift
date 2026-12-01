// VinxaRecordingIntents.swift
// AppIntents & Shortcuts for Back Tap, Action Button, Siri, and Control Center quick-recording.

import AppIntents
import AVFoundation
import Foundation
import Observation

// MARK: - Shared Coordinator Bridge

@MainActor
@Observable
final class QuickRecordingCoordinator {
    static let shared = QuickRecordingCoordinator()

    var pendingStart = false
    var pendingStop = false

    private init() {}

    func requestStart() {
        pendingStop = false
        pendingStart = true
    }

    func requestStop() {
        pendingStart = false
        pendingStop = true
    }

    func consumeStart() {
        pendingStart = false
    }

    func consumeStop() {
        pendingStop = false
    }
}

// MARK: - Intent Errors

enum VinxaIntentError: Swift.Error, CustomLocalizedStringResourceConvertible {
    case microphonePermissionDenied

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .microphonePermissionDenied:
            return "Microphone permission is required. Enable it in Settings → Privacy & Security → Microphone."
        }
    }
}

// MARK: - Start Recording Intent

struct StartVinxaRecordingIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Vinxa Recording"
    static let description = IntentDescription(
        "Immediately starts recording and transcribing in Vinxa. Ideal for Back Tap or Action Button."
    )
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let granted: Bool
        if #available(iOS 17.0, *) {
            granted = await AVAudioApplication.requestRecordPermission()
        } else {
            granted = await withCheckedContinuation { cont in
                AVAudioSession.sharedInstance().requestRecordPermission { ok in
                    cont.resume(returning: ok)
                }
            }
        }

        guard granted else {
            throw VinxaIntentError.microphonePermissionDenied
        }

        Haptics.recordStart()
        QuickRecordingCoordinator.shared.requestStart()

        return .result(dialog: "Recording started in Vinxa.")
    }
}

// MARK: - Stop Recording Intent

struct StopVinxaRecordingIntent: AppIntent {
    static let title: LocalizedStringResource = "Stop Vinxa Recording"
    static let description = IntentDescription(
        "Stops the active Vinxa recording and saves the session."
    )
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        Haptics.recordStop()
        QuickRecordingCoordinator.shared.requestStop()
        return .result(dialog: "Stopped Vinxa recording.")
    }
}

// MARK: - App Shortcuts Provider

struct VinxaShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartVinxaRecordingIntent(),
            phrases: [
                "Start recording in \(.applicationName)",
                "Quick record with \(.applicationName)",
                "Record meeting in \(.applicationName)"
            ],
            shortTitle: "Start Recording",
            systemImageName: "mic.fill"
        )
        AppShortcut(
            intent: StopVinxaRecordingIntent(),
            phrases: [
                "Stop recording in \(.applicationName)",
                "Finish recording in \(.applicationName)"
            ],
            shortTitle: "Stop Recording",
            systemImageName: "stop.circle.fill"
        )
    }
}

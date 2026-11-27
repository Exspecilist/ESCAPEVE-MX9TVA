// RecordingActivityAttributes.swift
// Shared ActivityAttributes definition for the Vinxa Live Activity & Dynamic Island.
// This file is compiled into both the main VinxaApp target and the VinxaRecordingWidget extension.

import ActivityKit
import Foundation

nonisolated struct RecordingActivityAttributes: ActivityAttributes {
    /// Static context set when the Live Activity is started.
    var sessionTitle: String
    var startDate: Date

    /// Dynamic state updated throughout the recording.
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var isRecording: Bool
        var isInterrupted: Bool
        var elapsedSeconds: Int
        var latestSpeaker: String?
        var latestSnippet: String?
        /// Normalized 6-bar audio levels (0.15 ... 1.0) for the Dynamic Island waveform.
        var waveformLevels: [Double] = [0.25, 0.45, 0.7, 0.55, 0.8, 0.35]
    }
}

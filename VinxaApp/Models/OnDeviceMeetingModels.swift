// OnDeviceMeetingModels.swift
// Data models for the 100% on-device transcription, diarization, and summarization pipeline.

import Foundation

// MARK: - Transcribed Segment

nonisolated struct TranscribedSegment: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var speakerId: String
    var text: String
    var startTime: TimeInterval
    var endTime: TimeInterval

    init(
        id: UUID = UUID(),
        speakerId: String = "Speaker 0",
        text: String,
        startTime: TimeInterval,
        endTime: TimeInterval
    ) {
        self.id = id
        self.speakerId = speakerId
        self.text = text
        self.startTime = startTime
        self.endTime = endTime
    }
}

// MARK: - Meeting Summary Result

nonisolated struct ActionItem: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var task: String
    var assignee: String?

    init(id: UUID = UUID(), task: String, assignee: String? = nil) {
        self.id = id
        self.task = task
        self.assignee = assignee
    }

    var formattedDescription: String {
        if let assignee, !assignee.isEmpty {
            return "[\(assignee)]: \(task)"
        }
        return task
    }
}

nonisolated struct MeetingSummaryResult: Codable, Hashable, Sendable {
    var overview: String
    var keyDecisions: [String]
    var actionItems: [ActionItem]

    static let empty = MeetingSummaryResult(
        overview: "",
        keyDecisions: [],
        actionItems: []
    )
}

// MARK: - SwiftData Persistence Bridge

extension Session {
    /// Persists on-device pipeline results into the existing SwiftData `Session` model.
    func applyOnDeviceResults(
        segments: [TranscribedSegment],
        summary: MeetingSummaryResult
    ) {
        self.lines = segments.map { segment in
            TranscriptLine(
                id: segment.id,
                timestamp: segment.startTime,
                text: segment.text,
                speaker: segment.speakerId
            )
        }
        self.summaryText = summary.overview
        self.decisions = summary.keyDecisions
        self.actionItems = summary.actionItems.map(\.formattedDescription)

        if let lastEnd = segments.map(\.endTime).max(), lastEnd > 0 {
            self.duration = max(self.duration, lastEnd)
        }
    }
}

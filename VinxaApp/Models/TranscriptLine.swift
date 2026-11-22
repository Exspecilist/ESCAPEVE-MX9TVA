// TranscriptLine.swift
// A single timestamped line of transcribed speech.
// Codable so it can be stored as a JSON blob inside Session (SwiftData).

import Foundation

struct TranscriptLine: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    /// Seconds from the start of the recording session.
    var timestamp: TimeInterval
    var text: String
    /// Reserved for Phase 2 speaker diarization; always nil in Phase 1.
    var speaker: String? = nil
}

// TimeFormat.swift
// Utility for formatting TimeInterval as mm:ss strings.

import Foundation

enum TimeFormat {
    /// Format a TimeInterval as "mm:ss", e.g. 125 → "02:05".
    static func mmss(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

// ProfanityFilterService.swift
// On-device, zero-latency profanity filter ("Enterprise Clean Mode") using word-boundary regexes.

import Foundation

nonisolated enum ProfanityFilterService {

    /// Word-boundary regex matching common profanity roots + morphological suffixes
    /// without matching benign substrings (e.g. "class", "assistant", "hello", "document").
    private static let regex: NSRegularExpression = {
        let roots = [
            "fuck", "shit", "bitch", "asshole", "bastard", "dick", "cock",
            "pussy", "cunt", "whore", "slut", "bullshit", "motherfucker",
            "goddamn", "damn", "crap", "piss", "twat", "wanker", "prick",
            "douche", "douchebag", "jackass", "dumbass", "fag", "faggot"
        ]
        let joined = roots.joined(separator: "|")
        let pattern = #"\b(?:"# + joined + #")(?:s|es|ed|ing|er|ers|head|heads|bag|bags|hole|holes)?\b"#
        return try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }()

    // MARK: - Core Filtering

    static func censor(_ text: String, mode: CensorMode) -> (text: String, redactedCount: Int) {
        guard mode != .off, !text.isEmpty else {
            return (text, 0)
        }

        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches = regex.matches(in: text, options: [], range: fullRange)
        guard !matches.isEmpty else {
            return (text, 0)
        }

        let mutable = NSMutableString(string: text)
        // Iterate in reverse so earlier NSRange offsets remain valid.
        for match in matches.reversed() {
            let word = nsText.substring(with: match.range)
            let replacement: String
            switch mode {
            case .off:
                replacement = word
            case .masked:
                if let first = word.first {
                    let stars = String(repeating: "*", count: max(3, word.count - 1))
                    replacement = "\(first)\(stars)"
                } else {
                    replacement = "***"
                }
            case .redacted:
                replacement = "[REDACTED]"
            }
            mutable.replaceCharacters(in: match.range, with: replacement)
        }

        return (mutable as String, matches.count)
    }

    static func censorLines(_ lines: [TranscriptLine], mode: CensorMode) -> [TranscriptLine] {
        guard mode != .off else { return lines }
        return lines.map { line in
            var copy = line
            copy.text = censor(line.text, mode: mode).text
            return copy
        }
    }

    static func containsProfanity(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }

    static func totalFilteredCount(in lines: [TranscriptLine], mode: CensorMode) -> Int {
        guard mode != .off else { return 0 }
        return lines.reduce(0) { sum, line in
            sum + censor(line.text, mode: mode).redactedCount
        }
    }

    static func censorSummary(_ result: MeetingSummaryResult, mode: CensorMode) -> MeetingSummaryResult {
        guard mode != .off else { return result }
        return MeetingSummaryResult(
            overview: censor(result.overview, mode: mode).text,
            keyDecisions: result.keyDecisions.map { censor($0, mode: mode).text },
            actionItems: result.actionItems.map { item in
                ActionItem(
                    id: item.id,
                    task: censor(item.task, mode: mode).text,
                    assignee: item.assignee
                )
            }
        )
    }
}

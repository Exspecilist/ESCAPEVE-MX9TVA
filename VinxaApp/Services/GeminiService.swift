// GeminiService.swift
// Provides AI Meeting Summaries:
// 1. On-Device Local NLP Summarizer (100% Free, Offline, No Credit Card / Payment needed, uses Apple NaturalLanguage).
// 2. Cloud LLM support (Groq Llama-3.3 / Gemini) if an API key is configured.
// Automatically falls back to On-Device summary if Cloud APIs fail or require billing.

import Foundation
import NaturalLanguage

struct MeetingSummary {
    var summary: String
    var decisions: [String]
    var actionItems: [String]
}

@MainActor
final class GeminiService {

    func generateSummary(for session: Session) async throws -> MeetingSummary {
        guard !session.lines.isEmpty else {
            throw NSError(domain: "Vinxa", code: 10,
                          userInfo: [NSLocalizedDescriptionKey: "No transcript to summarise."])
        }

        // 1. If Groq API key is set, try Groq (Free, no credit card required)
        if !APIKeys.groq.isEmpty && APIKeys.groq != "YOUR_GROQ_API_KEY" {
            do {
                return try await fetchGroqSummary(for: session)
            } catch {
                print("Groq failed, falling back to on-device summary: \(error.localizedDescription)")
            }
        }

        // 2. If Gemini API key is set and not a placeholder, try Gemini
        if !APIKeys.gemini.isEmpty && !APIKeys.gemini.starts(with: "AQ.") && APIKeys.gemini != "YOUR_GEMINI_API_KEY" {
            do {
                return try await fetchGeminiSummary(for: session)
            } catch {
                print("Gemini failed, falling back to on-device summary: \(error.localizedDescription)")
            }
        }

        // 3. 100% On-Device Local Summarization (Zero Cost, Zero Network, Works Always)
        return generateOnDeviceSummary(for: session)
    }

    // MARK: - On-Device NLP Summarizer (Apple NaturalLanguage Framework)

    private func generateOnDeviceSummary(for session: Session) -> MeetingSummary {
        let lines = session.lines
        let fullTranscript = lines.map { $0.text }.joined(separator: " ")

        // Extract key sentences
        let sentences = extractSentences(from: fullTranscript)
        let summaryText = buildExtractiveSummary(from: sentences, lines: lines)
        let decisions = detectDecisions(from: lines)
        let actionItems = detectActionItems(from: lines)

        return MeetingSummary(
            summary: summaryText,
            decisions: decisions,
            actionItems: actionItems
        )
    }

    private func extractSentences(from text: String) -> [String] {
        var sentences: [String] = []
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let sentence = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
            if !sentence.isEmpty && sentence.count > 10 {
                sentences.append(sentence)
            }
            return true
        }
        return sentences
    }

    private func buildExtractiveSummary(from sentences: [String], lines: [TranscriptLine]) -> String {
        guard !lines.isEmpty else { return "Meeting recorded with no spoken text." }

        // If very short conversation, join the lines cleanly
        if lines.count <= 3 {
            return lines.map { line in
                if let speaker = line.speaker {
                    return "\(speaker) stated: \"\(line.text)\""
                }
                return line.text
            }.joined(separator: " ")
        }

        // Score sentences by word frequency & information density
        let wordCounts = calculateWordFrequencies(lines.map(\.text).joined(separator: " "))
        var scoredSentences: [(sentence: String, score: Double)] = []

        let candidateSentences = sentences.isEmpty ? lines.map(\.text) : sentences

        for (index, sentence) in candidateSentences.enumerated() {
            var score: Double = 0
            let words = sentence.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            for word in words where word.count > 3 {
                score += Double(wordCounts[word] ?? 0)
            }
            // Give slight boost to early and late sentences in meeting
            if index == 0 || index == candidateSentences.count - 1 {
                score *= 1.2
            }
            scoredSentences.append((sentence, score))
        }

        // Pick top 2-3 most representative sentences
        let topSentences = scoredSentences
            .sorted { $0.score > $1.score }
            .prefix(3)
            .map { $0.sentence }

        if topSentences.isEmpty {
            return lines.first?.text ?? "Meeting concluded."
        }

        return topSentences.joined(separator: " ")
    }

    private func calculateWordFrequencies(_ text: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        let stopWords: Set<String> = [
            "the", "and", "a", "an", "in", "on", "at", "to", "for", "of", "with",
            "is", "are", "was", "were", "it", "this", "that", "these", "those",
            "i", "you", "he", "she", "we", "they", "me", "him", "her", "us", "them",
            "hello", "yeah", "okay", "um", "uh", "so", "like", "just", "know"
        ]

        let words = text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
        for word in words where word.count > 3 && !stopWords.contains(word) {
            counts[word, default: 0] += 1
        }
        return counts
    }

    private func detectDecisions(from lines: [TranscriptLine]) -> [String] {
        var decisions: [String] = []
        let decisionTriggers = [
            "agree", "agreed", "decide", "decided", "decision", "approved",
            "confirmed", "we will go with", "let's go with", "settled on",
            "finalize", "finalized", "conclusion", "chosen", "consensus"
        ]

        for line in lines {
            let lower = line.text.lowercased()
            for trigger in decisionTriggers where lower.contains(trigger) {
                let speakerPrefix = line.speaker != nil ? "\(line.speaker!): " : ""
                let cleaned = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !decisions.contains(where: { $0.contains(cleaned) }) {
                    decisions.append("\(speakerPrefix)\(cleaned)")
                }
                break
            }
        }
        return Array(decisions.prefix(5))
    }

    private func detectActionItems(from lines: [TranscriptLine]) -> [String] {
        var items: [String] = []
        let actionTriggers = [
            "will", "need to", "needs to", "action item", "todo", "follow up",
            "make sure to", "send", "email", "review", "schedule", "assign",
            "prepare", "share", "going to", "take care of", "check with"
        ]

        for line in lines {
            let lower = line.text.lowercased()
            for trigger in actionTriggers where lower.contains(trigger) {
                let speakerPrefix = line.speaker != nil ? "(\(line.speaker!)) " : ""
                let cleaned = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !items.contains(where: { $0.contains(cleaned) }) {
                    items.append("\(speakerPrefix)\(cleaned)")
                }
                break
            }
        }
        return Array(items.prefix(5))
    }

    // MARK: - Groq Cloud LLM (Completely Free, No Credit Card, Llama 3.3)

    private func fetchGroqSummary(for session: Session) async throws -> MeetingSummary {
        let endpoint = "https://api.groq.com/openai/v1/chat/completions"
        let transcript = formatTranscript(for: session)

        let prompt = """
        You are an executive meeting assistant. Analyze the transcript and reply with ONLY a raw JSON object (no markdown, no backticks).

        Format:
        {
          "summary": "2-3 concise sentences summarizing what was discussed.",
          "decisions": ["Decision 1", "Decision 2"],
          "actionItems": ["Action item 1", "Action item 2"]
        }

        Transcript:
        \(transcript)
        """

        var request = URLRequest(url: URL(string: endpoint)!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(APIKeys.groq)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": "llama-3.3-70b-versatile",
            "messages": [
                ["role": "user", "content": prompt]
            ],
            "temperature": 0.2
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw NSError(domain: "Vinxa", code: 20, userInfo: [NSLocalizedDescriptionKey: "Groq API error."])
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String
        else {
            throw NSError(domain: "Vinxa", code: 21, userInfo: [NSLocalizedDescriptionKey: "Malformed Groq response."])
        }

        return try parseJSON(content)
    }

    // MARK: - Gemini Cloud API

    private func fetchGeminiSummary(for session: Session) async throws -> MeetingSummary {
        let endpoint = "https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent"
        let transcript = formatTranscript(for: session)

        let prompt = """
        Analyze this meeting transcript and output JSON only (no markdown):
        {
          "summary": "2-3 sentence overview",
          "decisions": ["Item 1"],
          "actionItems": ["Item 1"]
        }
        Transcript:
        \(transcript)
        """

        var request = URLRequest(url: URL(string: "\(endpoint)?key=\(APIKeys.gemini)")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "contents": [["parts": [["text": prompt]]]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw NSError(domain: "Vinxa", code: 30, userInfo: [NSLocalizedDescriptionKey: "Gemini API error."])
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let text = parts.first?["text"] as? String
        else {
            throw NSError(domain: "Vinxa", code: 31, userInfo: [NSLocalizedDescriptionKey: "Malformed Gemini response."])
        }

        return try parseJSON(text)
    }

    // MARK: - Utilities

    private func formatTranscript(for session: Session) -> String {
        session.lines.map { line in
            let prefix = line.speaker.map { "\($0): " } ?? ""
            return "[\(TimeFormat.mmss(line.timestamp))] \(prefix)\(line.text)"
        }.joined(separator: "\n")
    }

    private func parseJSON(_ text: String) throws -> MeetingSummary {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let data = cleaned.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw NSError(domain: "Vinxa", code: 40, userInfo: [NSLocalizedDescriptionKey: "JSON parse failed."])
        }

        return MeetingSummary(
            summary: json["summary"] as? String ?? "",
            decisions: json["decisions"] as? [String] ?? [],
            actionItems: json["actionItems"] as? [String] ?? []
        )
    }

    // MARK: - Cross-Meeting Q&A

    func answerCrossMeetingQuestion(
        systemPrompt: String,
        userPrompt: String
    ) async throws -> String {
        if !APIKeys.groq.isEmpty && APIKeys.groq != "YOUR_GROQ_API_KEY" {
            do {
                return try await fetchGroqChat(systemPrompt: systemPrompt, userPrompt: userPrompt)
            } catch {
                print("Groq chat failed, trying Gemini fallback: \(error.localizedDescription)")
            }
        }

        if !APIKeys.gemini.isEmpty && !APIKeys.gemini.starts(with: "AQ.") && APIKeys.gemini != "YOUR_GEMINI_API_KEY" {
            return try await fetchGeminiChat(systemPrompt: systemPrompt, userPrompt: userPrompt)
        }

        throw NSError(
            domain: "Vinxa",
            code: 50,
            userInfo: [NSLocalizedDescriptionKey: "No cloud LLM API key configured."]
        )
    }

    private func fetchGroqChat(systemPrompt: String, userPrompt: String) async throws -> String {
        let endpoint = "https://api.groq.com/openai/v1/chat/completions"
        var request = URLRequest(url: URL(string: endpoint)!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(APIKeys.groq)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        let body: [String: Any] = [
            "model": "llama-3.3-70b-versatile",
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt]
            ],
            "temperature": 0.2
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw NSError(domain: "Vinxa", code: 20, userInfo: [NSLocalizedDescriptionKey: "Groq API error."])
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String
        else {
            throw NSError(domain: "Vinxa", code: 21, userInfo: [NSLocalizedDescriptionKey: "Malformed Groq response."])
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func fetchGeminiChat(systemPrompt: String, userPrompt: String) async throws -> String {
        let endpoint = "https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent"
        var request = URLRequest(url: URL(string: "\(endpoint)?key=\(APIKeys.gemini)")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        let combinedPrompt = "\(systemPrompt)\n\n\(userPrompt)"
        let body: [String: Any] = [
            "contents": [["parts": [["text": combinedPrompt]]]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw NSError(domain: "Vinxa", code: 30, userInfo: [NSLocalizedDescriptionKey: "Gemini API error."])
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let text = parts.first?["text"] as? String
        else {
            throw NSError(domain: "Vinxa", code: 31, userInfo: [NSLocalizedDescriptionKey: "Malformed Gemini response."])
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

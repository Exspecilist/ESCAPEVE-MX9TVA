// CrossMeetingChatService.swift
// 2-Layer Local Retrieval + Hybrid LLM Answering across all saved Vinxa meetings.

import Foundation
import Observation

struct VinxaChatMessage: Identifiable, Equatable {
    enum Role: Equatable {
        case user
        case assistant
    }

    let id: UUID
    let role: Role
    let text: String
    let timestamp: Date
    let referencedSessionIDs: [UUID]

    init(
        id: UUID = UUID(),
        role: Role,
        text: String,
        timestamp: Date = Date(),
        referencedSessionIDs: [UUID] = []
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.timestamp = timestamp
        self.referencedSessionIDs = referencedSessionIDs
    }
}

struct CrossMeetingContext {
    let promptContext: String
    let matchedSessions: [Session]
}

@MainActor
@Observable
final class CrossMeetingChatService {

    var messages: [VinxaChatMessage] = []
    var isThinking = false
    var errorMessage: String?

    private let geminiService = GeminiService()

    private static let stopWords: Set<String> = [
        "a", "an", "and", "any", "are", "as", "at", "be", "but", "by",
        "can", "did", "do", "does", "for", "from", "had", "has", "have",
        "he", "her", "here", "his", "how", "i", "if", "in", "into", "is",
        "it", "its", "just", "me", "my", "no", "not", "of", "on", "or",
        "our", "out", "over", "said", "say", "she", "should", "so", "some",
        "tell", "than", "that", "the", "their", "them", "then", "there",
        "these", "they", "this", "to", "today", "up", "us", "was", "we",
        "were", "what", "when", "where", "which", "who", "why", "will",
        "with", "would", "you", "your", "all", "about", "meetings", "meeting"
    ]

    private static let systemPrompt = """
    You are Vinxa AI, a personal cross-meeting focus assistant.
    Answer concisely using ONLY the provided meeting digests and transcript quotes.
    Highlight what needs focus, open action items, decisions, and blockers clearly with bullet points.
    Reference meeting titles when citing specific details.
    Never invent facts, owners, or dates that are not present in the meetings. If the answer isn't in the meetings, say so clearly.
    """

    func clearChat() {
        messages = []
        errorMessage = nil
    }

    func sendMessage(
        _ query: String,
        sessions: [Session],
        downloadManager: ModelDownloadManager
    ) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isThinking else { return }

        errorMessage = nil
        messages.append(VinxaChatMessage(role: .user, text: trimmed))
        isThinking = true

        defer { isThinking = false }

        guard !sessions.isEmpty else {
            messages.append(
                VinxaChatMessage(
                    role: .assistant,
                    text: "You don't have any recorded meetings yet. Record a meeting or send the Meeting Bot to a call first, then ask me anything across your notes."
                )
            )
            return
        }

        let retrieval = buildContext(for: trimmed, sessions: sessions)
        let userPrompt = """
        User Question:
        \(trimmed)

        \(retrieval.promptContext)
        """

        let answer: String
        do {
            answer = try await generateAnswer(
                userPrompt: userPrompt,
                query: trimmed,
                sessions: sessions,
                downloadManager: downloadManager
            )
        } catch {
            answer = buildOfflineExtractiveFallback(
                query: trimmed,
                sessions: retrieval.matchedSessions.isEmpty ? Array(sessions.prefix(5)) : retrieval.matchedSessions
            )
        }

        let citedIDs = retrieval.matchedSessions.map(\.id)
        messages.append(
            VinxaChatMessage(
                role: .assistant,
                text: answer,
                referencedSessionIDs: citedIDs
            )
        )
    }

    // MARK: - 2-Layer Local Retrieval

    func buildContext(for query: String, sessions: [Session]) -> CrossMeetingContext {
        let sortedSessions = sessions.sorted { $0.createdAt > $1.createdAt }
        let recentSessions = Array(sortedSessions.prefix(15))

        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short

        // Layer 1: Compact Meeting Digests (up to 15 most recent)
        var digestBlocks: [String] = []
        var referencedMap: [UUID: Session] = [:]

        for session in recentSessions {
            let mode = session.censorMode
            let title = ProfanityFilterService.censor(session.title, mode: mode).text
            let dateStr = dateFormatter.string(from: session.createdAt)

            var lines: [String] = ["## \(title) (\(dateStr))"]
            if let summary = session.summaryText, !summary.isEmpty {
                let cleanSummary = ProfanityFilterService.censor(summary, mode: mode).text
                lines.append("Summary: \(cleanSummary)")
            }
            if !session.decisions.isEmpty {
                let cleanDecisions = session.decisions.map {
                    "- \(ProfanityFilterService.censor($0, mode: mode).text)"
                }.joined(separator: "\n")
                lines.append("Decisions:\n\(cleanDecisions)")
            }
            if !session.actionItems.isEmpty {
                let cleanActions = session.actionItems.map {
                    "- \(ProfanityFilterService.censor($0, mode: mode).text)"
                }.joined(separator: "\n")
                lines.append("Action Items:\n\(cleanActions)")
            }
            if session.summaryText == nil && session.decisions.isEmpty && session.actionItems.isEmpty {
                let preview = session.lines.prefix(3).map {
                    ProfanityFilterService.censor($0.text, mode: mode).text
                }.joined(separator: " ")
                if !preview.isEmpty {
                    lines.append("Snippet: \(preview)")
                }
            }

            digestBlocks.append(lines.joined(separator: "\n"))
        }

        // Layer 2: Keyword Quote Retrieval across ALL sessions
        let tokens = tokenizeQuery(query)
        struct ScoredQuote {
            let session: Session
            let formatted: String
            let score: Double
        }

        var scoredQuotes: [ScoredQuote] = []
        for session in sortedSessions {
            let mode = session.censorMode
            let cleanTitle = ProfanityFilterService.censor(session.title, mode: mode).text
            let titleLower = cleanTitle.lowercased()

            // Score session title match as a small boost
            let titleMatches = tokens.filter { titleLower.contains($0) }.count

            for line in session.lines {
                let cleanText = ProfanityFilterService.censor(line.text, mode: mode).text
                let lowerText = cleanText.lowercased()
                let speaker = line.speaker ?? "Speaker"

                var score = Double(titleMatches) * 0.5
                if tokens.isEmpty {
                    // Broad query ("What needs focus today?") -> sample recent substantive lines
                    if cleanText.count > 25 {
                        score += 1.0
                    }
                } else {
                    for token in tokens {
                        if lowerText.contains(token) {
                            score += 2.0
                        }
                        if speaker.lowercased().contains(token) {
                            score += 1.5
                        }
                    }
                }

                if score > 0 {
                    let formatted = "[\(cleanTitle) • \(TimeFormat.mmss(line.timestamp)) • \(speaker)]: \(cleanText)"
                    scoredQuotes.append(ScoredQuote(session: session, formatted: formatted, score: score))
                }
            }
        }

        let topQuotes = scoredQuotes
            .sorted { $0.score > $1.score }
            .prefix(10)

        var matchedSessions: [Session] = []
        for quote in topQuotes {
            if referencedMap[quote.session.id] == nil {
                referencedMap[quote.session.id] = quote.session
                matchedSessions.append(quote.session)
            }
        }

        // If query matched no specific lines (or was broad), cite up to 4 recent meetings that have summaries/action items
        if matchedSessions.isEmpty {
            for session in recentSessions.prefix(4) {
                if referencedMap[session.id] == nil {
                    referencedMap[session.id] = session
                    matchedSessions.append(session)
                }
            }
        }

        var contextSections: [String] = []
        if !digestBlocks.isEmpty {
            contextSections.append("=== MEETING DIGESTS ===\n" + digestBlocks.joined(separator: "\n\n"))
        }
        if !topQuotes.isEmpty {
            let quoteLines = topQuotes.map(\.formatted).joined(separator: "\n")
            contextSections.append("=== RELEVANT TRANSCRIPT QUOTES ===\n" + quoteLines)
        }

        return CrossMeetingContext(
            promptContext: contextSections.joined(separator: "\n\n"),
            matchedSessions: Array(matchedSessions.prefix(5))
        )
    }

    // MARK: - Hybrid LLM Answering

    private func generateAnswer(
        userPrompt: String,
        query: String,
        sessions: [Session],
        downloadManager: ModelDownloadManager
    ) async throws -> String {
        downloadManager.checkModelStatus()
        let engine = AppSettings.shared.summarizationEngine

        // Prefer On-Device LLM if explicitly selected and ready
        if engine == .onDeviceLLM && downloadManager.llmStatus.isReady {
            let local = LocalSummarizationService(modelDirectory: downloadManager.llmModelDirectory)
            return try await local.answerCrossMeetingQuestion(
                systemPrompt: Self.systemPrompt,
                userPrompt: userPrompt
            )
        }

        // Try Cloud LLM (Groq / Gemini) if configured
        do {
            return try await geminiService.answerCrossMeetingQuestion(
                systemPrompt: Self.systemPrompt,
                userPrompt: userPrompt
            )
        } catch {
            // Fall back to On-Device MLX Llama 3.2 1B if downloaded
            if downloadManager.llmStatus.isReady {
                let local = LocalSummarizationService(modelDirectory: downloadManager.llmModelDirectory)
                return try await local.answerCrossMeetingQuestion(
                    systemPrompt: Self.systemPrompt,
                    userPrompt: userPrompt
                )
            }
            throw error
        }
    }

    private func tokenizeQuery(_ query: String) -> [String] {
        let rawTokens = query
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 2 && !Self.stopWords.contains($0) }
        return Array(Set(rawTokens))
    }

    private func buildOfflineExtractiveFallback(query: String, sessions: [Session]) -> String {
        var bullets: [String] = []

        for session in sessions.prefix(5) {
            let mode = session.censorMode
            let title = ProfanityFilterService.censor(session.title, mode: mode).text
            if !session.actionItems.isEmpty {
                let actions = session.actionItems.prefix(2).map {
                    ProfanityFilterService.censor($0, mode: mode).text
                }.joined(separator: "; ")
                bullets.append("• **\(title)** — Action Items: \(actions)")
            } else if let summary = session.summaryText, !summary.isEmpty {
                let clean = ProfanityFilterService.censor(summary, mode: mode).text
                bullets.append("• **\(title)** — \(clean)")
            }
        }

        if bullets.isEmpty {
            return "I found \(sessions.count) saved meeting(s), but none have summaries or matching transcript quotes yet. Open a meeting and tap Summarize, or configure a Cloud/On-Device AI model in Settings."
        }

        return "Here is what I found across your recent meetings (offline digest mode):\n\n" + bullets.joined(separator: "\n")
    }
}

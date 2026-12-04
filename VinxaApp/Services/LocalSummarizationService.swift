// LocalSummarizationService.swift
// On-device structured meeting summarization using MLX Swift + Llama 3.2 1B-Instruct (4-bit).
// Enforces strict memory release (GPU cache flush + container deallocation) after inference.

import Foundation
import MLX
import MLXLLM
import MLXLMCommon

enum LocalSummarizationError: LocalizedError {
    case modelNotDownloaded(URL)
    case emptyTranscript
    case generationFailed(String)

    var errorDescription: String? {
        switch self {
        case .modelNotDownloaded(let url):
            return "Llama 3.2 1B model not found at \(url.path). Please download models first."
        case .emptyTranscript:
            return "Cannot summarize an empty transcript."
        case .generationFailed(let reason):
            return "On-device summarization failed: \(reason)"
        }
    }
}

actor LocalSummarizationService {

    private let modelDirectory: URL

    init(modelDirectory: URL) {
        self.modelDirectory = modelDirectory
    }

    /// Summarizes diarized transcript segments using 4-bit quantized Llama 3.2 1B via MLX Swift.
    /// Explicitly deallocates the model container and clears the MLX GPU cache upon completion.
    func generateSummary(segments: [TranscribedSegment]) async throws -> MeetingSummaryResult {
        guard !segments.isEmpty else {
            throw LocalSummarizationError.emptyTranscript
        }
        guard FileManager.default.fileExists(atPath: modelDirectory.path) else {
            throw LocalSummarizationError.modelNotDownloaded(modelDirectory)
        }

        // Format transcript as "Speaker 0: ...\nSpeaker 1: ..."
        let formattedTranscript = formatTranscript(segments)

        // Cap MLX buffer cache to stay safely under iOS Jetsam limits on base 6GB/8GB iPhones.
        MLX.GPU.set(cacheLimit: 20 * 1024 * 1024)

        let configuration = ModelConfiguration(directory: modelDirectory)
        var modelContainer: ModelContainer? = try await LLMModelFactory.shared.loadContainer(
            configuration: configuration
        )

        // Always release the SLM and flush Metal/MLX memory buffers when exiting.
        defer {
            modelContainer = nil
            MLX.GPU.clearCache()
        }

        guard let container = modelContainer else {
            throw LocalSummarizationError.modelNotDownloaded(modelDirectory)
        }

        let messages: [Chat.Message] = [
            .system(Self.systemPrompt),
            .user("Summarize the following meeting transcript:\n\n\(formattedTranscript)")
        ]

        let userInput = UserInput(chat: messages)
        let parameters = GenerateParameters(
            maxTokens: 512,
            temperature: 0.2,
            topP: 0.9,
            repetitionPenalty: 1.1
        )

        let rawOutput: String = try await container.perform { context in
            let input = try await context.processor.prepare(input: userInput)
            let result = try MLXLMCommon.generate(
                input: input,
                parameters: parameters,
                context: context
            ) { (_: [Int]) -> GenerateDisposition in
                .more
            }
            return result.output
        }

        // Explicitly drop container before parsing.
        modelContainer = nil
        MLX.GPU.clearCache()

        return Self.parseMarkdownSummary(rawOutput)
    }

    /// Answers a cross-meeting question on-device using 4-bit quantized Llama 3.2 1B via MLX Swift.
    func answerCrossMeetingQuestion(
        systemPrompt: String,
        userPrompt: String
    ) async throws -> String {
        guard FileManager.default.fileExists(atPath: modelDirectory.path) else {
            throw LocalSummarizationError.modelNotDownloaded(modelDirectory)
        }

        MLX.GPU.set(cacheLimit: 20 * 1024 * 1024)

        let configuration = ModelConfiguration(directory: modelDirectory)
        var modelContainer: ModelContainer? = try await LLMModelFactory.shared.loadContainer(
            configuration: configuration
        )

        defer {
            modelContainer = nil
            MLX.GPU.clearCache()
        }

        guard let container = modelContainer else {
            throw LocalSummarizationError.modelNotDownloaded(modelDirectory)
        }

        let messages: [Chat.Message] = [
            .system(systemPrompt),
            .user(userPrompt)
        ]

        let userInput = UserInput(chat: messages)
        let parameters = GenerateParameters(
            maxTokens: 450,
            temperature: 0.2,
            topP: 0.9,
            repetitionPenalty: 1.1
        )

        let rawOutput: String = try await container.perform { context in
            let input = try await context.processor.prepare(input: userInput)
            let result = try MLXLMCommon.generate(
                input: input,
                parameters: parameters,
                context: context
            ) { (_: [Int]) -> GenerateDisposition in
                .more
            }
            return result.output
        }

        return rawOutput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Formatting & Prompt

    private func formatTranscript(_ segments: [TranscribedSegment]) -> String {
        segments
            .map { "\($0.speakerId): \($0.text)" }
            .joined(separator: "\n")
    }

    private static let systemPrompt = """
    You are a precise meeting assistant. Summarize the transcript strictly in the Markdown format below with no extra commentary before or after:

    ### Overview
    A concise 2-3 sentence summary of the meeting.

    ### Key Decisions
    - Decision 1
    - Decision 2

    ### Action Items
    - [Speaker/Owner]: Specific task
    """

    // MARK: - Markdown Output Parser

    static func parseMarkdownSummary(_ raw: String) -> MeetingSummaryResult {
        enum Section {
            case none, overview, decisions, actionItems
        }

        var currentSection: Section = .none
        var overviewLines: [String] = []
        var decisions: [String] = []
        var actionItems: [ActionItem] = []

        let lines = raw.components(separatedBy: .newlines)

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }

            let lower = line.lowercased()
            if lower.hasPrefix("### overview") ||
                lower.hasPrefix("### summary") ||
                lower.hasPrefix("### meeting summary") ||
                lower.hasPrefix("### meeting transcript summary") ||
                lower == "overview:" {
                currentSection = .overview
                continue
            } else if lower.hasPrefix("### key decisions") || lower == "key decisions:" {
                currentSection = .decisions
                continue
            } else if lower.hasPrefix("### action items") || lower == "action items:" {
                currentSection = .actionItems
                continue
            } else if line.hasPrefix("###") {
                currentSection = .none
                continue
            }

            switch currentSection {
            case .overview:
                overviewLines.append(line)

            case .decisions:
                let cleaned = stripBulletPrefix(line)
                if !cleaned.isEmpty && !isPlaceholder(cleaned) {
                    decisions.append(cleaned)
                }

            case .actionItems:
                let cleaned = stripBulletPrefix(line)
                if !cleaned.isEmpty {
                    let item = parseActionItem(cleaned)
                    if !isPlaceholder(item.task) {
                        actionItems.append(item)
                    }
                }

            case .none:
                break
            }
        }

        let overview = overviewLines.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)

        return MeetingSummaryResult(
            overview: overview.isEmpty ? raw.trimmingCharacters(in: .whitespacesAndNewlines) : overview,
            keyDecisions: decisions,
            actionItems: actionItems
        )
    }

    private static func stripBulletPrefix(_ line: String) -> String {
        var text = line
        for prefix in ["- [ ] ", "- [x] ", "- ", "* ", "• "] {
            if text.hasPrefix(prefix) {
                text = String(text.dropFirst(prefix.count))
                break
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseActionItem(_ line: String) -> ActionItem {
        // Matches "[Owner]: Task" or "[Owner] Task"
        if line.hasPrefix("["), let closeBracket = line.firstIndex(of: "]") {
            let owner = String(line[line.index(after: line.startIndex)..<closeBracket])
                .trimmingCharacters(in: .whitespaces)
            var remainder = String(line[line.index(after: closeBracket)...])
                .trimmingCharacters(in: .whitespaces)
            if remainder.hasPrefix(":") {
                remainder = String(remainder.dropFirst()).trimmingCharacters(in: .whitespaces)
            }
            return ActionItem(task: remainder.isEmpty ? line : remainder, assignee: owner.isEmpty ? nil : owner)
        }

        // Matches "Speaker 0: Task"
        if let colonIndex = line.firstIndex(of: ":") {
            let candidateOwner = String(line[..<colonIndex]).trimmingCharacters(in: .whitespaces)
            let candidateTask = String(line[line.index(after: colonIndex)...]).trimmingCharacters(in: .whitespaces)
            if !candidateOwner.isEmpty && candidateOwner.count <= 24 && !candidateTask.isEmpty {
                return ActionItem(task: candidateTask, assignee: candidateOwner)
            }
        }

        return ActionItem(task: line, assignee: nil)
    }

    private static func isPlaceholder(_ text: String) -> Bool {
        let lower = text.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)).lowercased()
        return lower == "none" ||
            lower == "none noted" ||
            lower == "n/a" ||
            lower == "no decisions" ||
            lower == "no action items"
    }
}

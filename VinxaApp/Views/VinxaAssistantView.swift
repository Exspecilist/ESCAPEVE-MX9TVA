// VinxaAssistantView.swift
// Dedicated Cross-Meeting AI Chatbot ("Ask Vinxa") — Coastal Scrapbook style.

import SwiftData
import SwiftUI

struct VinxaAssistantView: View {
    @Query(sort: \Session.createdAt, order: .reverse) private var sessions: [Session]

    @State private var chatService = CrossMeetingChatService()
    @State private var downloadManager = ModelDownloadManager()
    @State private var inputText = ""
    @FocusState private var isInputFocused: Bool

    private let starterPrompts = [
        "What needs focus today?",
        "List all open action items",
        "Recap my recent meetings",
        "Any blockers or risks?"
    ]

    private var totalActionItems: Int {
        sessions.reduce(0) { $0 + $1.actionItems.count }
    }

    private var totalDecisions: Int {
        sessions.reduce(0) { $0 + $1.decisions.count }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ScrapbookBackground(showsLocalBadge: true)

                VStack(spacing: 0) {
                    headerBar

                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 16) {
                                if chatService.messages.isEmpty {
                                    emptyStartState
                                } else {
                                    chatThread
                                }

                                if chatService.isThinking {
                                    thinkingIndicator
                                        .id("thinking-indicator")
                                }

                                Color.clear
                                    .frame(height: 1)
                                    .id("bottom-anchor")
                            }
                            .padding(.horizontal, 18)
                            .padding(.top, 10)
                            .padding(.bottom, 18)
                        }
                        .onChange(of: chatService.messages.count) { _, _ in
                            withAnimation(.easeOut(duration: 0.25)) {
                                proxy.scrollTo("bottom-anchor", anchor: .bottom)
                            }
                        }
                        .onChange(of: chatService.isThinking) { _, thinking in
                            if thinking {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    proxy.scrollTo("thinking-indicator", anchor: .bottom)
                                }
                            }
                        }
                    }

                    bottomInputBar
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AppTheme.steelSky)

                Text("Ask Vinxa")
                    .font(AppTheme.displayFont(24, bold: true))
                    .foregroundStyle(AppTheme.inkPrimary)
            }

            Spacer()

            if !chatService.messages.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        chatService.clearChat()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Clear Chat")
                            .font(AppTheme.handFont(14))
                    }
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .inkCapsuleBorder(lineWidth: 1.3, fillColor: AppTheme.paperCard.opacity(0.9))
                }
                .buttonStyle(SquishButtonStyle())
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    // MARK: - Empty / Start State

    private var emptyStartState: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Shared Memory Focus Card
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(AppTheme.seaGlass.opacity(0.72))
                            .frame(width: 38, height: 38)
                            .overlay(Circle().stroke(AppTheme.inkPrimary, lineWidth: 1.3))
                        Image(systemName: "brain.head.profile")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(AppTheme.inkPrimary)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Shared Memory")
                            .font(AppTheme.handFont(19))
                            .foregroundStyle(AppTheme.inkPrimary)
                        Text("Cross-meeting intelligence & focus")
                            .font(AppTheme.handFont(14))
                            .foregroundStyle(AppTheme.inkSecondary)
                    }

                    Spacer()
                }

                Text("Across \(sessions.count) \(sessions.count == 1 ? "meeting" : "meetings") • \(totalActionItems) Action Items • \(totalDecisions) Decisions")
                    .font(AppTheme.handFont(15.5))
                    .foregroundStyle(AppTheme.deepOcean)
                    .padding(.top, 2)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .inkBorder(cornerRadius: 18, lineWidth: 1.6, fillColor: AppTheme.paperCard.opacity(0.92))

            VStack(alignment: .leading, spacing: 10) {
                Text("QUICK PROMPTS")
                    .font(AppTheme.handFont(13.5))
                    .tracking(0.8)
                    .foregroundStyle(AppTheme.inkSecondary)
                    .padding(.leading, 4)

                VStack(spacing: 10) {
                    ForEach(starterPrompts, id: \.self) { prompt in
                        Button {
                            submitPrompt(prompt)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "sparkle")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(AppTheme.steelSky)
                                Text(prompt)
                                    .font(AppTheme.handFont(17))
                                    .foregroundStyle(AppTheme.inkPrimary)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(AppTheme.inkSecondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 13)
                            .inkBorder(cornerRadius: 14, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.9))
                        }
                        .buttonStyle(SquishButtonStyle())
                    }
                }
            }
        }
        .padding(.top, 6)
    }

    // MARK: - Chat Thread

    private var chatThread: some View {
        LazyVStack(spacing: 14) {
            ForEach(chatService.messages) { message in
                messageRow(message)
            }
        }
    }

    @ViewBuilder
    private func messageRow(_ message: VinxaChatMessage) -> some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 48)
                Text(message.text)
                    .font(AppTheme.handFont(16.5))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .inkBorder(cornerRadius: 16, lineWidth: 1.4, fillColor: AppTheme.seaGlass.opacity(0.5))
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(AppTheme.seaGlass.opacity(0.65))
                            .frame(width: 30, height: 30)
                            .overlay(Circle().stroke(AppTheme.inkPrimary, lineWidth: 1.2))
                        Image(systemName: "sparkles")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AppTheme.inkPrimary)
                    }
                    .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 10) {
                        Text(markdownAttributed(message.text))
                            .font(AppTheme.handFont(16))
                            .lineSpacing(3)
                            .foregroundStyle(AppTheme.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        let citedSessions = message.referencedSessionIDs.compactMap { id in
                            sessions.first(where: { $0.id == id })
                        }

                        if !citedSessions.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(citedSessions) { session in
                                        NavigationLink(destination: NotesView(session: session)) {
                                            HStack(spacing: 5) {
                                                Image(systemName: "doc.text")
                                                    .font(.system(size: 11, weight: .semibold))
                                                Text(session.title)
                                                    .font(AppTheme.handFont(13))
                                                    .lineLimit(1)
                                            }
                                            .foregroundStyle(AppTheme.inkPrimary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .inkCapsuleBorder(lineWidth: 1.1, fillColor: AppTheme.seaGlass.opacity(0.45))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .inkBorder(cornerRadius: 16, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.92))
                }
            }
        }
    }

    private var thinkingIndicator: some View {
        HStack(spacing: 10) {
            ProgressView()
                .tint(AppTheme.deepOcean)
                .scaleEffect(0.85)
            Text("Searching across \(sessions.count) meetings…")
                .font(AppTheme.handFont(15))
                .foregroundStyle(AppTheme.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .inkBorder(cornerRadius: 14, lineWidth: 1.4, fillColor: AppTheme.paperCard.opacity(0.9))
    }

    // MARK: - Bottom Input Bar

    private var bottomInputBar: some View {
        HStack(spacing: 10) {
            TextField("Ask across all meetings...", text: $inputText, axis: .vertical)
                .lineLimit(1...4)
                .font(AppTheme.handFont(16.5))
                .foregroundStyle(AppTheme.inkPrimary)
                .focused($isInputFocused)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .inkCapsuleBorder(
                    lineWidth: isInputFocused ? 1.8 : 1.5,
                    fillColor: AppTheme.paperCard.opacity(0.95)
                )

            Button {
                let text = inputText
                inputText = ""
                submitPrompt(text)
            } label: {
                let canSend = !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !chatService.isThinking
                ZStack {
                    Circle()
                        .fill(canSend ? AppTheme.coralReef : AppTheme.coralReef.opacity(0.75))
                        .frame(width: 40, height: 40)
                        .overlay(
                            Circle()
                                .stroke(AppTheme.inkPrimary, lineWidth: 1.5)
                        )

                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(AppTheme.paperCard)
                }
            }
            .buttonStyle(SquishButtonStyle())
            .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || chatService.isThinking)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    // MARK: - Actions & Helpers

    private func submitPrompt(_ prompt: String) {
        isInputFocused = false
        Task {
            await chatService.sendMessage(
                prompt,
                sessions: sessions,
                downloadManager: downloadManager
            )
        }
    }

    private func markdownAttributed(_ raw: String) -> AttributedString {
        if let parsed = try? AttributedString(
            markdown: raw,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        ) {
            return parsed
        }
        return AttributedString(raw)
    }
}

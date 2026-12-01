// TeamsBotView.swift
// Dedicated page for the Microsoft Teams Meeting Listener Bot ("Vinxa AI NoteTaker").

import SwiftData
import SwiftUI

struct TeamsBotView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable private var settings = AppSettings.shared

    @State private var botService = TeamsBotService()
    @State private var downloadManager = ModelDownloadManager()
    @State private var gemini = GeminiService()

    @State private var meetingURL = ""
    @State private var botName = "Vinxa AI NoteTaker"
    @State private var isSummarizing = false
    @State private var savedSession: Session?

    var body: some View {
        ZStack {
            VinxaTheme.background.ignoresSafeArea()
            ambientGlow

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    connectionHeaderCard

                    if botService.botState.isActiveSession || !botService.liveLines.isEmpty {
                        liveSessionPanel
                    } else {
                        joinFormCard
                    }

                    if let error = botService.errorMessage {
                        errorBanner(error)
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle("Meeting Bot")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(VinxaTheme.background, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .navigationDestination(item: $savedSession) { session in
            NotesView(session: session)
        }
        .task {
            await botService.checkHealth()
        }
    }

    // MARK: - Connection Header Card

    private var connectionHeaderCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .fill(connectionDotColor)
                        .frame(width: 9, height: 9)
                        .shadow(color: connectionDotColor.opacity(0.6), radius: 4)

                    Text("Mac Companion Bridge")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(VinxaTheme.textPrimary)
                }

                Spacer()

                Text(connectionStatusText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(connectionDotColor)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(connectionDotColor.opacity(0.12), in: Capsule())
            }

            HStack(spacing: 10) {
                TextField("http://192.168.1.x:8787", text: $settings.teamsBotServerURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(VinxaTheme.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                Button {
                    Task { await botService.checkHealth() }
                } label: {
                    if case .checking = botService.connectionStatus {
                        ProgressView()
                            .tint(VinxaTheme.teal)
                            .frame(width: 52, height: 34)
                    } else {
                        Text("Test")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.black)
                            .frame(width: 52, height: 34)
                            .background(VinxaTheme.teal)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
                .buttonStyle(SquishButtonStyle())
            }
        }
        .padding(16)
        .background(VinxaTheme.cardBackground)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(VinxaTheme.cardBorder, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - Join Form Card

    private var joinFormCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "video.badge.waveform")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(VinxaTheme.teal)
                Text("Join Teams or Google Meet")
                    .font(.headline)
                    .foregroundStyle(VinxaTheme.textPrimary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Meeting Link")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(VinxaTheme.textSecondary)

                TextField("Paste Microsoft Teams or Google Meet link", text: $meetingURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(.system(size: 13.5))
                    .foregroundStyle(VinxaTheme.textPrimary)
                    .padding(12)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Bot Display Name")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(VinxaTheme.textSecondary)

                TextField("Vinxa AI NoteTaker", text: $botName)
                    .font(.system(size: 13.5))
                    .foregroundStyle(VinxaTheme.textPrimary)
                    .padding(12)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Button {
                Task {
                    await botService.joinMeeting(meetingURL: meetingURL, botName: botName)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "paperplane.fill")
                    Text("Send Bot to Meeting")
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(VinxaTheme.brandGradient)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(SquishButtonStyle())
            .disabled(meetingURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(meetingURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.55 : 1.0)
        }
        .padding(16)
        .background(VinxaTheme.cardBackground)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(VinxaTheme.cardBorder, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - Live Session Panel

    private var liveSessionPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 7) {
                    if botService.botState == .inCall {
                        Circle()
                            .fill(VinxaTheme.teal)
                            .frame(width: 8, height: 8)
                    } else {
                        ProgressView()
                            .scaleEffect(0.75)
                            .tint(VinxaTheme.teal)
                    }

                    Text(botService.botState.label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(VinxaTheme.teal)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(VinxaTheme.teal.opacity(0.12), in: Capsule())

                Spacer()

                Text(TimeFormat.mmss(botService.elapsed))
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundStyle(VinxaTheme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.06), in: Capsule())
            }

            Divider()
                .overlay(VinxaTheme.cardBorder)

            // Live Scrolling Transcript
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if botService.liveLines.isEmpty {
                            Text("Waiting for speech from meeting…")
                                .font(.caption)
                                .foregroundStyle(VinxaTheme.textMuted)
                                .padding(.vertical, 12)
                        } else {
                            ForEach(botService.liveLines) { line in
                                let displayText = ProfanityFilterService.censor(
                                    line.text,
                                    mode: settings.censorMode
                                ).text
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(line.speaker ?? "Teams Audio")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(VinxaTheme.teal)
                                        Text(TimeFormat.mmss(line.timestamp))
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(VinxaTheme.textMuted)
                                    }
                                    Text(displayText)
                                        .font(.subheadline)
                                        .foregroundStyle(VinxaTheme.textPrimary)
                                }
                                .id(line.id)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 200, maxHeight: 340)
                .onChange(of: botService.liveLines.count) { _, _ in
                    if let last = botService.liveLines.last {
                        withAnimation {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            Button {
                Task { await endAndSummarize() }
            } label: {
                HStack(spacing: 8) {
                    if isSummarizing {
                        ProgressView().tint(.white)
                        Text("Summarizing…")
                    } else {
                        Image(systemName: "stop.circle.fill")
                        Text("End & Summarize")
                    }
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(VinxaTheme.recordingRed)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(SquishButtonStyle())
            .disabled(isSummarizing)
        }
        .padding(16)
        .background(VinxaTheme.cardBackground)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(VinxaTheme.cardBorder, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - End & Summarize

    private func endAndSummarize() async {
        let capturedLines = botService.liveLines
        let capturedDuration = botService.elapsed
        await botService.leaveMeeting()

        isSummarizing = true
        defer { isSummarizing = false }

        let now = Date()
        let prefix = meetingURL.lowercased().contains("meet.google.com") ? "Meet" : "Teams"
        let title = "\(prefix) – \(now.formatted(date: .abbreviated, time: .shortened))"
        let session = Session(
            title: title,
            createdAt: now,
            duration: capturedDuration,
            lines: capturedLines,
            censorModeRaw: settings.censorMode.rawValue
        )
        modelContext.insert(session)

        if !capturedLines.isEmpty {
            do {
                downloadManager.checkModelStatus()
                if settings.summarizationEngine == .onDeviceLLM, downloadManager.llmStatus.isReady {
                    let segments = capturedLines.enumerated().map { idx, line in
                        let nextTime = idx + 1 < capturedLines.count
                            ? capturedLines[idx + 1].timestamp
                            : max(line.timestamp, capturedDuration)
                        return TranscribedSegment(
                            id: line.id,
                            speakerId: line.speaker ?? "Teams Audio",
                            text: line.text,
                            startTime: line.timestamp,
                            endTime: nextTime
                        )
                    }
                    let local = LocalSummarizationService(modelDirectory: downloadManager.llmModelDirectory)
                    let result = try await local.generateSummary(segments: segments)
                    session.summaryText = result.overview
                    session.decisions = result.keyDecisions
                    session.actionItems = result.actionItems.map(\.formattedDescription)
                } else {
                    let result = try await gemini.generateSummary(for: session)
                    session.summaryText = result.summary
                    session.decisions = result.decisions
                    session.actionItems = result.actionItems
                }
            } catch {
                // Save transcript even if summary fails; user can regenerate in NotesView.
                botService.errorMessage = "Saved transcript (summary pending): \(error.localizedDescription)"
            }
        }

        try? modelContext.save()
        savedSession = session
    }

    // MARK: - Helpers

    private var connectionDotColor: Color {
        switch botService.connectionStatus {
        case .connected: return VinxaTheme.teal
        case .checking, .unknown: return .orange
        case .offline: return VinxaTheme.recordingRed
        }
    }

    private var connectionStatusText: String {
        switch botService.connectionStatus {
        case .connected: return "Connected"
        case .checking: return "Checking…"
        case .unknown: return "Not Checked"
        case .offline: return "Offline"
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(VinxaTheme.textPrimary)
            Spacer()
        }
        .padding(12)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var ambientGlow: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [VinxaTheme.teal.opacity(0.16), VinxaTheme.violet.opacity(0.14), Color.clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: 200
                )
            )
            .frame(width: 340, height: 340)
            .blur(radius: 70)
            .offset(x: 90, y: -220)
            .allowsHitTesting(false)
    }
}

#Preview {
    NavigationStack {
        TeamsBotView()
    }
    .modelContainer(for: Session.self, inMemory: true)
}

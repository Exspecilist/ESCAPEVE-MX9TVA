// TeamsBotView.swift
// Dedicated page for the Microsoft Teams & Google Meet Listener Bot — Coastal Scrapbook style.

import SwiftData
import SwiftUI

struct TeamsBotView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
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
            ScrapbookBackground(showsLocalBadge: true)

            VStack(spacing: 0) {
                topNavBar
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 6)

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
                    .padding(.bottom, 56)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $savedSession) { session in
            NotesView(session: session)
        }
        .task {
            await botService.checkHealth()
        }
    }

    // MARK: - Top Nav Bar

    private var topNavBar: some View {
        ZStack {
            Text("Meeting Bot")
                .font(AppTheme.displayFont(22, bold: true))
                .foregroundStyle(AppTheme.inkPrimary)

            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AppTheme.inkPrimary)
                        .frame(width: 40, height: 40)
                        .inkCapsuleBorder(lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.85))
                }
                .buttonStyle(SquishButtonStyle())

                Spacer()
            }
        }
    }

    // MARK: - Connection Header Card

    private var connectionHeaderCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .fill(connectionDotColor)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(AppTheme.inkPrimary, lineWidth: 1))

                    Text("Mac Companion Bridge")
                        .font(AppTheme.handFont(17.5))
                        .foregroundStyle(AppTheme.inkPrimary)
                }

                Spacer()

                Text(connectionStatusText)
                    .font(AppTheme.handFont(13.5))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 3)
                    .inkCapsuleBorder(lineWidth: 1.2, fillColor: connectionDotColor.opacity(0.75))
            }

            HStack(spacing: 10) {
                TextField("http://192.168.1.x:8787", text: $settings.teamsBotServerURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(AppTheme.monoFont(13))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .inkCapsuleBorder(lineWidth: 1.3, fillColor: AppTheme.paperCard.opacity(0.92))

                Button {
                    Task { await botService.checkHealth() }
                } label: {
                    ZStack {
                        TornPaperShape(seed: 15, jagHeight: 2.0, stepWidth: 6.0)
                            .fill(AppTheme.seaGlass.opacity(0.85))
                            .overlay(
                                TornPaperShape(seed: 15, jagHeight: 2.0, stepWidth: 6.0)
                                    .stroke(AppTheme.inkPrimary, lineWidth: 1.3)
                            )

                        if case .checking = botService.connectionStatus {
                            ProgressView()
                                .tint(AppTheme.inkPrimary)
                        } else {
                            Text("Test")
                                .font(AppTheme.handFont(16))
                                .foregroundStyle(AppTheme.inkPrimary)
                        }
                    }
                    .frame(width: 62, height: 38)
                }
                .buttonStyle(SquishButtonStyle())
            }
        }
        .padding(16)
        .inkBorder(cornerRadius: 16, lineWidth: 1.6, fillColor: AppTheme.paperCard.opacity(0.9))
    }

    // MARK: - Join Form Card

    private var joinFormCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "video")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AppTheme.inkPrimary)
                Text("Join Teams or Google Meet")
                    .font(AppTheme.handFont(19))
                    .foregroundStyle(AppTheme.inkPrimary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Meeting Link")
                    .font(AppTheme.handFont(15))
                    .foregroundStyle(AppTheme.inkPrimary)

                TextField("Paste Microsoft Teams or Google Meet link", text: $meetingURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(AppTheme.handFont(15.5))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .inkCapsuleBorder(lineWidth: 1.3, fillColor: AppTheme.paperCard.opacity(0.95))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Bot Display Name")
                    .font(AppTheme.handFont(15))
                    .foregroundStyle(AppTheme.inkPrimary)

                TextField("Vinxa AI NoteTaker", text: $botName)
                    .font(AppTheme.handFont(15.5))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .inkCapsuleBorder(lineWidth: 1.3, fillColor: AppTheme.paperCard.opacity(0.95))
            }

            Button {
                Task {
                    await botService.joinMeeting(meetingURL: meetingURL, botName: botName)
                }
            } label: {
                ZStack {
                    TornPaperShape(seed: 27, jagHeight: 2.5, stepWidth: 7.5)
                        .fill(AppTheme.recordCardGradient)
                        .overlay(
                            TornPaperShape(seed: 27, jagHeight: 2.5, stepWidth: 7.5)
                                .stroke(AppTheme.inkPrimary, lineWidth: 1.5)
                        )
                        .shadow(color: AppTheme.inkPrimary.opacity(0.14), radius: 3, x: 0, y: 2)

                    HStack(spacing: 8) {
                        Image(systemName: "paperplane")
                        Text("Send Bot to Meeting")
                    }
                    .font(AppTheme.handFont(18))
                    .foregroundStyle(AppTheme.inkPrimary)
                }
                .frame(height: 50)
            }
            .buttonStyle(SquishButtonStyle())
            .disabled(meetingURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(meetingURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.6 : 1.0)
        }
        .padding(16)
        .inkBorder(cornerRadius: 16, lineWidth: 1.6, fillColor: AppTheme.paperCard.opacity(0.9))
    }

    // MARK: - Live Session Panel

    private var liveSessionPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 7) {
                    if botService.botState == .inCall {
                        Circle()
                            .fill(AppTheme.seaGlass)
                            .frame(width: 9, height: 9)
                            .overlay(Circle().stroke(AppTheme.inkPrimary, lineWidth: 1))
                    } else {
                        ProgressView()
                            .scaleEffect(0.75)
                            .tint(AppTheme.deepOcean)
                    }

                    Text(botService.botState.label)
                        .font(AppTheme.handFont(14))
                        .foregroundStyle(AppTheme.inkPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .inkCapsuleBorder(lineWidth: 1.1, fillColor: AppTheme.seaGlass.opacity(0.6))

                Spacer()

                Text(TimeFormat.mmss(botService.elapsed))
                    .font(AppTheme.monoFont(14))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .inkCapsuleBorder(lineWidth: 1.1, fillColor: AppTheme.paperCard)
            }

            Rectangle()
                .fill(AppTheme.inkPrimary.opacity(0.25))
                .frame(height: 1)

            // Live Scrolling Transcript
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if botService.liveLines.isEmpty {
                            Text("Waiting for speech from meeting…")
                                .font(AppTheme.handFont(15))
                                .foregroundStyle(AppTheme.inkMuted)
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
                                            .font(AppTheme.handFont(13))
                                            .foregroundStyle(AppTheme.deepOcean)
                                        Text(TimeFormat.mmss(line.timestamp))
                                            .font(AppTheme.monoFont(11))
                                            .foregroundStyle(AppTheme.inkSecondary)
                                    }
                                    Text(displayText)
                                        .font(AppTheme.handFont(16))
                                        .foregroundStyle(AppTheme.inkPrimary)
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
                        ProgressView().tint(AppTheme.inkPrimary)
                        Text("Summarizing…")
                    } else {
                        Image(systemName: "stop.circle.fill")
                        Text("End & Summarize")
                    }
                }
                .font(AppTheme.handFont(18))
            }
            .buttonStyle(TornPaperButtonStyle(stripColor: AppTheme.coralReef, seed: 33, height: 52))
            .disabled(isSummarizing)
        }
        .padding(16)
        .inkBorder(cornerRadius: 16, lineWidth: 1.6, fillColor: AppTheme.paperCard.opacity(0.9))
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
                botService.errorMessage = "Saved transcript (summary pending): \(error.localizedDescription)"
            }
        }

        try? modelContext.save()
        savedSession = session
    }

    // MARK: - Helpers

    private var connectionDotColor: Color {
        switch botService.connectionStatus {
        case .connected: return AppTheme.seaGlass
        case .checking, .unknown: return AppTheme.sunWarm
        case .offline: return AppTheme.coralReef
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
                .foregroundStyle(AppTheme.coralReef)
            Text(message)
                .font(AppTheme.handFont(14))
                .foregroundStyle(AppTheme.inkPrimary)
            Spacer()
        }
        .padding(12)
        .inkBorder(cornerRadius: 12, lineWidth: 1.3, fillColor: AppTheme.coralReef.opacity(0.18))
    }
}

#Preview {
    NavigationStack {
        TeamsBotView()
    }
    .modelContainer(for: Session.self, inMemory: true)
}

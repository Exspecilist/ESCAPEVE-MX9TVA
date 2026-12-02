// NotesView.swift
// Coastal Scrapbook session notes — AI Summary, Decisions, Action Items, and Transcript.

import SwiftUI
import SwiftData

struct NotesView: View {
    @Bindable var session: Session
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var gemini = GeminiService()
    @State private var downloadManager = ModelDownloadManager()
    @State private var summaryState: SummaryState = .idle
    @State private var pdfItem: IdentifiableURL? = nil
    @State private var showRenameAlert = false
    @State private var renameText = ""

    private var activeCensorMode: CensorMode {
        session.censorMode
    }

    private var filteredWordCount: Int {
        let mode = activeCensorMode == .off ? CensorMode.masked : activeCensorMode
        return ProfanityFilterService.totalFilteredCount(in: session.lines, mode: mode)
    }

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
                        headerSection
                            .padding(.horizontal, 20)
                            .padding(.top, 6)

                        summaryCard
                            .padding(.horizontal, 20)

                        Rectangle()
                            .fill(AppTheme.inkPrimary.opacity(0.3))
                            .frame(height: 1)
                            .padding(.horizontal, 20)

                        transcriptSection
                            .padding(.horizontal, 20)

                        Spacer(minLength: 56)
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $pdfItem) { item in
            ShareSheet(url: item.url)
        }
        .alert("Rename Recording", isPresented: $showRenameAlert) {
            TextField("Meeting Title", text: $renameText)
            Button("Cancel", role: .cancel) { }
            Button("Save") {
                let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    session.title = trimmed
                    try? modelContext.save()
                }
            }
        }
        .task {
            if session.summaryText == nil && !session.lines.isEmpty {
                await generateSummary()
            } else if session.summaryText != nil {
                summaryState = .ready
            }
        }
    }

    // MARK: - Top Nav Bar

    private var topNavBar: some View {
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

            HStack(spacing: 16) {
                Button {
                    let url = PDFExportService.export(session: session)
                    pdfItem = IdentifiableURL(url: url)
                } label: {
                    Image(systemName: "doc.richtext")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AppTheme.inkPrimary)
                }

                ShareLink(item: session.exportText) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AppTheme.inkPrimary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .inkCapsuleBorder(lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.85))
        }
    }

    // MARK: - Header Section

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                renameText = session.title
                showRenameAlert = true
            } label: {
                HStack(spacing: 8) {
                    Text(session.title)
                        .font(AppTheme.displayFont(24, bold: true))
                        .foregroundStyle(AppTheme.inkPrimary)
                        .multilineTextAlignment(.leading)

                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AppTheme.inkSecondary)
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "calendar")
                        .font(.system(size: 11.5))
                    Text(session.createdAt, format: .dateTime.day().month().year().hour().minute())
                        .font(AppTheme.handFont(14))
                }
                .foregroundStyle(AppTheme.inkSecondary)

                Text(TimeFormat.mmss(session.duration))
                    .font(AppTheme.monoFont(12))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .inkCapsuleBorder(lineWidth: 1.2, fillColor: AppTheme.paperCard.opacity(0.9))

                Menu {
                    ForEach(CensorMode.allCases) { mode in
                        Button {
                            session.censorMode = mode
                            try? modelContext.save()
                        } label: {
                            if session.censorMode == mode {
                                Label(mode.title, systemImage: "checkmark")
                            } else {
                                Text(mode.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: session.censorMode == .off ? "eye" : "shield.checkered")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Censor: \(session.censorMode.shortLabel)")
                            .font(AppTheme.handFont(13))
                            .lineLimit(1)
                    }
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .inkCapsuleBorder(
                        lineWidth: 1.2,
                        fillColor: session.censorMode == .off
                            ? AppTheme.paperCard.opacity(0.85)
                            : AppTheme.seaGlass.opacity(0.72)
                    )
                }

                if AzureSyncService.shared.isKeyUnlocked || session.syncStatus == .synced {
                    Text(session.syncStatus.label)
                        .font(AppTheme.handFont(12))
                        .foregroundStyle(session.syncStatus == .synced ? AppTheme.deepOcean : AppTheme.coralReef)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .inkCapsuleBorder(
                            lineWidth: 1.1,
                            fillColor: (session.syncStatus == .synced ? AppTheme.seaGlass : AppTheme.coralReef).opacity(0.35)
                        )
                }
            }
        }
    }

    // MARK: - AI Summary Card

    @ViewBuilder
    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AppTheme.inkPrimary)

                    Text("AI Summary")
                        .font(AppTheme.handFont(20))
                        .foregroundStyle(AppTheme.inkPrimary)
                }

                Spacer()

                Button {
                    Task { await generateSummary() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Regenerate")
                            .font(AppTheme.handFont(13.5))
                    }
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .inkCapsuleBorder(lineWidth: 1.2, fillColor: AppTheme.seaGlass.opacity(0.75))
                }
                .buttonStyle(SquishButtonStyle())
            }

            switch summaryState {
            case .idle:
                EmptyView()

            case .loading:
                HStack(spacing: 12) {
                    ProgressView()
                        .tint(AppTheme.deepOcean)
                    Text("Generating summary & action items…")
                        .font(AppTheme.handFont(15))
                        .foregroundStyle(AppTheme.inkSecondary)
                }
                .padding(.vertical, 6)

            case .ready:
                if let summary = session.summaryText, !summary.isEmpty {
                    let displaySummary = ProfanityFilterService.censor(summary, mode: activeCensorMode).text
                    Text(displaySummary)
                        .font(AppTheme.handFont(16.5))
                        .lineSpacing(3)
                        .foregroundStyle(AppTheme.inkPrimary)

                    if !session.decisions.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("DECISIONS")
                                .font(AppTheme.handFont(14))
                                .foregroundStyle(AppTheme.deepOcean)
                                .tracking(0.6)

                            ForEach(session.decisions, id: \.self) { decision in
                                let displayDecision = ProfanityFilterService.censor(decision, mode: activeCensorMode).text
                                HStack(alignment: .top, spacing: 8) {
                                    ZStack {
                                        Circle()
                                            .fill(AppTheme.seaGlass.opacity(0.75))
                                            .frame(width: 18, height: 18)
                                            .overlay(Circle().stroke(AppTheme.inkPrimary, lineWidth: 1))
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundStyle(AppTheme.inkPrimary)
                                    }
                                    .padding(.top, 2)

                                    Text(displayDecision)
                                        .font(AppTheme.handFont(15.5))
                                        .foregroundStyle(AppTheme.inkPrimary)
                                }
                            }
                        }
                        .padding(.top, 4)
                    }

                    if !session.actionItems.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("ACTION ITEMS")
                                .font(AppTheme.handFont(14))
                                .foregroundStyle(AppTheme.coralReef)
                                .tracking(0.6)

                            ForEach(session.actionItems, id: \.self) { item in
                                let displayItem = ProfanityFilterService.censor(item, mode: activeCensorMode).text
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "square")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(AppTheme.coralReef)
                                        .padding(.top, 2)

                                    Text(displayItem)
                                        .font(AppTheme.handFont(15.5))
                                        .foregroundStyle(AppTheme.inkPrimary)
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                } else {
                    Text("Summary and action items will appear after recording.")
                        .font(AppTheme.handFont(15))
                        .foregroundStyle(AppTheme.inkMuted)
                }

            case .failed(let msg):
                VStack(alignment: .leading, spacing: 6) {
                    Text("Summary unavailable")
                        .font(AppTheme.handFont(16))
                        .foregroundStyle(AppTheme.inkPrimary)

                    Text(msg)
                        .font(AppTheme.handFont(14))
                        .foregroundStyle(AppTheme.inkSecondary)

                    Button("Retry") {
                        Task { await generateSummary() }
                    }
                    .font(AppTheme.handFont(15))
                    .foregroundStyle(AppTheme.deepOcean)
                    .padding(.top, 4)
                }
            }
        }
        .padding(16)
        .inkBorder(cornerRadius: 16, lineWidth: 1.6, fillColor: AppTheme.paperCard.opacity(0.9))
    }

    // MARK: - Transcript Section

    @ViewBuilder
    private var transcriptSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text("Transcript")
                    .font(AppTheme.handFont(20))
                    .foregroundStyle(AppTheme.inkPrimary)

                if filteredWordCount > 0 {
                    Text("\(filteredWordCount) filtered")
                        .font(AppTheme.handFont(12.5))
                        .foregroundStyle(AppTheme.inkPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .inkCapsuleBorder(
                            lineWidth: 1.1,
                            fillColor: (activeCensorMode != .off ? AppTheme.steelSky : AppTheme.paperWarm).opacity(0.65)
                        )
                }

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        session.censorMode = (session.censorMode == .off) ? .masked : .off
                        try? modelContext.save()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: activeCensorMode != .off ? "shield.checkered" : "eye")
                            .font(.system(size: 11, weight: .semibold))
                        Text(activeCensorMode != .off ? "Clean" : "Original")
                            .font(AppTheme.handFont(13))
                    }
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .inkCapsuleBorder(
                        lineWidth: 1.1,
                        fillColor: activeCensorMode != .off
                            ? AppTheme.seaGlass.opacity(0.7)
                            : AppTheme.paperCard.opacity(0.85)
                    )
                }
            }

            if session.lines.isEmpty {
                Text("No transcript available.")
                    .font(AppTheme.handFont(15))
                    .foregroundStyle(AppTheme.inkMuted)
            } else {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(session.lines) { line in
                        let displayText = ProfanityFilterService.censor(
                            line.text,
                            mode: activeCensorMode
                        ).text

                        HStack(alignment: .top, spacing: 10) {
                            Text(TimeFormat.mmss(line.timestamp))
                                .font(AppTheme.monoFont(12))
                                .foregroundStyle(AppTheme.inkPrimary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .inkCapsuleBorder(lineWidth: 1, fillColor: AppTheme.steelSky.opacity(0.65))
                                .padding(.top, 2)

                            VStack(alignment: .leading, spacing: 4) {
                                if let speaker = line.speaker {
                                    Text(speaker)
                                        .font(AppTheme.handFont(13.5))
                                        .foregroundStyle(AppTheme.inkPrimary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 1.5)
                                        .inkCapsuleBorder(
                                            lineWidth: 1,
                                            fillColor: speaker.contains("2")
                                                ? AppTheme.coralReef.opacity(0.45)
                                                : AppTheme.seaGlass.opacity(0.65)
                                        )
                                }

                                Text(highlightedRedactedText(displayText))
                                    .font(AppTheme.handFont(17))
                                    .lineSpacing(2.5)
                                    .foregroundStyle(AppTheme.inkPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }

    private func highlightedRedactedText(_ raw: String) -> AttributedString {
        var attr = AttributedString(raw)
        var searchStart = attr.startIndex
        while let range = attr[searchStart...].range(of: "[REDACTED]") {
            attr[range].backgroundColor = AppTheme.paperWarm
            searchStart = range.upperBound
        }
        return attr
    }

    // MARK: - Action

    private func generateSummary() async {
        summaryState = .loading
        do {
            downloadManager.checkModelStatus()
            let engine = AppSettings.shared.summarizationEngine

            switch engine {
            case .onDeviceLLM:
                guard downloadManager.llmStatus.isReady else {
                    throw NSError(
                        domain: "Vinxa",
                        code: 20,
                        userInfo: [NSLocalizedDescriptionKey: "Local LLM not downloaded. Open Settings to download it or switch to Cloud/Apple NLP."]
                    )
                }
                let segments: [TranscribedSegment] = session.lines.enumerated().map { idx, line in
                    let nextTime = idx + 1 < session.lines.count
                        ? session.lines[idx + 1].timestamp
                        : max(line.timestamp, session.duration)
                    return TranscribedSegment(
                        id: line.id,
                        speakerId: line.speaker ?? "Speaker 0",
                        text: line.text,
                        startTime: line.timestamp,
                        endTime: nextTime
                    )
                }
                let localService = LocalSummarizationService(
                    modelDirectory: downloadManager.llmModelDirectory
                )
                let result = try await localService.generateSummary(segments: segments)
                session.summaryText = result.overview
                session.decisions = result.keyDecisions
                session.actionItems = result.actionItems.map(\.formattedDescription)

            case .cloudGemini, .appleNLP:
                let result = try await gemini.generateSummary(for: session)
                session.summaryText = result.summary
                session.decisions = result.decisions
                session.actionItems = result.actionItems
            }

            try? modelContext.save()
            summaryState = .ready
            Task {
                await AzureSyncService.shared.syncSession(session, context: modelContext)
            }
        } catch {
            summaryState = .failed(error.localizedDescription)
        }
    }
}

// MARK: - State

private enum SummaryState: Equatable {
    case idle, loading, ready, failed(String)
}

// MARK: - Identifiable URL wrapper for .sheet

private struct IdentifiableURL: Identifiable {
    let id = UUID()
    let url: URL
}

// MARK: - PDF Share Sheet

private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

#Preview {
    NavigationStack {
        NotesView(session: Session(
            title: "Executive Sync · Product Review",
            duration: 184,
            lines: [
                TranscriptLine(timestamp: 0, text: "Let's review the iOS 18 design handoff.", speaker: "Speaker 1"),
                TranscriptLine(timestamp: 5, text: "Looks great, the waveform matches Figma.", speaker: "Speaker 2"),
                TranscriptLine(timestamp: 12, text: "We will ship Phase 1 and 2 today.", speaker: "Speaker 1")
            ]
        ))
        .modelContainer(for: Session.self, inMemory: true)
    }
}

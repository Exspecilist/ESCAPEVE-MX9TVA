// NotesView.swift
// Rebuilt according to the Figma "Vinxa" design system.
// Displays saved meeting session with AI Summary, Decisions, Action Items, and Transcript.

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
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Header Metadata & Editable Title
                headerSection
                    .padding(.horizontal, 20)
                    .padding(.top, 14)

                // AI Summary & Action Items Card
                summaryCard
                    .padding(.horizontal, 20)

                Divider()
                    .overlay(Color.white.opacity(0.08))
                    .padding(.horizontal, 20)

                // Transcript Section
                transcriptSection
                    .padding(.horizontal, 20)

                Spacer(minLength: 40)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                VinxaTheme.background
                ambientGlows
            }
            .ignoresSafeArea()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(VinxaTheme.background, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                // PDF Export
                Button {
                    let url = PDFExportService.export(session: session)
                    pdfItem = IdentifiableURL(url: url)
                } label: {
                    Image(systemName: "doc.richtext")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(VinxaTheme.teal)
                }

                // Plain-Text Share
                ShareLink(item: session.exportText) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.85))
                }
            }
        }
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

    // MARK: - Ambient Glows

    private var ambientGlows: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [VinxaTheme.teal.opacity(0.12), Color.clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 200
                    )
                )
                .frame(width: 400, height: 400)
                .blur(radius: 70)
                .offset(x: -80, y: -200)
                .allowsHitTesting(false)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [VinxaTheme.violet.opacity(0.14), Color.clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 180
                    )
                )
                .frame(width: 300, height: 300)
                .blur(radius: 60)
                .offset(x: 80, y: 120)
                .allowsHitTesting(false)
        }
        .clipped()
        .allowsHitTesting(false)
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
                        .font(.system(size: 24, weight: .bold))
                        .tracking(-0.4)
                        .foregroundStyle(VinxaTheme.textPrimary)
                        .multilineTextAlignment(.leading)

                    Image(systemName: "pencil")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(VinxaTheme.textMuted)
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                // Date label
                HStack(spacing: 4) {
                    Image(systemName: "calendar")
                        .font(.system(size: 11))
                    Text(session.createdAt, format: .dateTime.day().month().year().hour().minute())
                        .font(.system(size: 12))
                }
                .foregroundStyle(VinxaTheme.textSecondary)

                Text("•")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.white.opacity(0.25))

                // Duration badge
                Text(TimeFormat.mmss(session.duration))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(VinxaTheme.textTeal)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(VinxaTheme.teal.opacity(0.08))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(VinxaTheme.teal.opacity(0.25), lineWidth: 0.8))

                // Per-recording Clean Mode Menu pill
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
                            .font(.system(size: 10, weight: .semibold))
                        Text("Clean: \(session.censorMode.shortLabel)")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(session.censorMode == .off ? VinxaTheme.textSecondary : VinxaTheme.teal)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        (session.censorMode == .off ? Color.white : VinxaTheme.teal).opacity(0.1),
                        in: Capsule()
                    )
                }
            }
        }
    }

    // MARK: - AI Summary Card

    @ViewBuilder
    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Card Header
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(VinxaTheme.teal)

                    Text("AI Summary")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(VinxaTheme.textPrimary)
                }

                Spacer()

                Button {
                    Task { await generateSummary() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Regenerate")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(VinxaTheme.teal)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(VinxaTheme.teal.opacity(0.1))
                    .clipShape(Capsule())
                }
            }

            // Card Body based on state
            switch summaryState {
            case .idle:
                EmptyView()

            case .loading:
                HStack(spacing: 12) {
                    ProgressView()
                        .tint(VinxaTheme.teal)
                    Text("Generating summary & action items…")
                        .font(.system(size: 13))
                        .foregroundStyle(VinxaTheme.textSecondary)
                }
                .padding(.vertical, 6)

            case .ready:
                if let summary = session.summaryText, !summary.isEmpty {
                    let displaySummary = ProfanityFilterService.censor(summary, mode: activeCensorMode).text
                    // Summary paragraph
                    Text(displaySummary)
                        .font(.system(size: 14, weight: .regular))
                        .lineSpacing(3)
                        .foregroundStyle(VinxaTheme.textPrimary.opacity(0.92))

                    // Decisions section
                    if !session.decisions.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Decisions")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(VinxaTheme.teal)
                                .textCase(.uppercase)
                                .tracking(0.5)

                            ForEach(session.decisions, id: \.self) { decision in
                                let displayDecision = ProfanityFilterService.censor(decision, mode: activeCensorMode).text
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 13))
                                        .foregroundStyle(VinxaTheme.teal)
                                        .padding(.top, 2)

                                    Text(displayDecision)
                                        .font(.system(size: 13))
                                        .foregroundStyle(VinxaTheme.textPrimary)
                                }
                            }
                        }
                        .padding(.top, 4)
                    }

                    // Action Items section
                    if !session.actionItems.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Action Items")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(VinxaTheme.lightViolet)
                                .textCase(.uppercase)
                                .tracking(0.5)

                            ForEach(session.actionItems, id: \.self) { item in
                                let displayItem = ProfanityFilterService.censor(item, mode: activeCensorMode).text
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "square")
                                        .font(.system(size: 13))
                                        .foregroundStyle(VinxaTheme.lightViolet)
                                        .padding(.top, 2)

                                    Text(displayItem)
                                        .font(.system(size: 13))
                                        .foregroundStyle(VinxaTheme.textPrimary)
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                } else {
                    Text("Summary and action items will appear after recording.")
                        .font(.system(size: 13))
                        .foregroundStyle(VinxaTheme.textMuted)
                }

            case .failed(let msg):
                VStack(alignment: .leading, spacing: 6) {
                    Text("Summary unavailable")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(VinxaTheme.textPrimary)

                    Text(msg)
                        .font(.system(size: 12))
                        .foregroundStyle(VinxaTheme.textSecondary)

                    Button("Retry") {
                        Task { await generateSummary() }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(VinxaTheme.teal)
                    .padding(.top, 4)
                }
            }
        }
        .padding(16)
        .background(VinxaTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(VinxaTheme.cardBorder, lineWidth: 1)
        )
    }

    // MARK: - Transcript Section

    @ViewBuilder
    private var transcriptSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("Transcript")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(VinxaTheme.textPrimary)

                if filteredWordCount > 0 {
                    Text("\(filteredWordCount) filtered")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(activeCensorMode != .off ? VinxaTheme.teal : VinxaTheme.textMuted)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            (activeCensorMode != .off ? VinxaTheme.teal : Color.white).opacity(0.1),
                            in: Capsule()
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
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(activeCensorMode != .off ? VinxaTheme.teal : VinxaTheme.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        (activeCensorMode != .off ? VinxaTheme.teal : Color.white).opacity(0.1),
                        in: Capsule()
                    )
                }
            }

            if session.lines.isEmpty {
                Text("No transcript available.")
                    .font(.system(size: 13))
                    .foregroundStyle(VinxaTheme.textMuted)
            } else {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(session.lines) { line in
                        let displayText = ProfanityFilterService.censor(
                            line.text,
                            mode: activeCensorMode
                        ).text
                        HStack(alignment: .top, spacing: 10) {
                            Text(TimeFormat.mmss(line.timestamp))
                                .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.38))
                                .frame(width: 38, alignment: .leading)
                                .padding(.top, 2)

                            VStack(alignment: .leading, spacing: 3) {
                                if let speaker = line.speaker {
                                    Text(speaker)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(
                                            speaker.contains("2") ? VinxaTheme.lightViolet : VinxaTheme.teal
                                        )
                                }

                                Text(displayText)
                                    .font(.system(size: 14.5, weight: .medium))
                                    .lineSpacing(2.5)
                                    .foregroundStyle(VinxaTheme.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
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

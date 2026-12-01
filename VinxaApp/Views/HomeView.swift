// HomeView.swift
// Rebuilt according to the Figma "Vinxa Recording Experience" design system.

import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Session.createdAt, order: .reverse) private var sessions: [Session]

    @State private var recordingService = RecordingService()
    @State private var downloadManager = ModelDownloadManager()
    @State private var coordinator = QuickRecordingCoordinator.shared
    @State private var pipeline: MeetingProcessingPipeline?
    @State private var showModelSetup = false
    @State private var showSettings = false
    @State private var showRecording = false
    @State private var showRecordingConsent = false
    @State private var showPermissionAlert = false
    @State private var sessionToRename: Session? = nil
    @State private var renameText = ""
    @State private var searchText = ""
    @State private var isSearchActive = false

    var filteredSessions: [Session] {
        if searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            return sessions
        }
        return sessions.filter { session in
            session.title.localizedCaseInsensitiveContains(searchText) ||
            session.lines.contains { $0.text.localizedCaseInsensitiveContains(searchText) }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Header Title Bar
                headerBar
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 12)

                // Optional Search Bar
                if isSearchActive {
                    searchBar
                        .padding(.horizontal, 20)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // Saved Sessions Feed or Empty State
                if sessions.isEmpty {
                    emptyState
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    sessionList
                }

                // Thumb-Reach Primary Record Trigger
                thumbZoneRecordButton
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    VinxaTheme.background
                    ambientBackdrop
                }
                .ignoresSafeArea()
            }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top) {
                if let err = recordingService.permissionError {
                    PermissionBanner(message: err)
                }
            }
            .fullScreenCover(isPresented: $showRecording) {
                RecordingView(service: recordingService, onStop: saveSession)
            }
            .sheet(isPresented: $showRecordingConsent) {
                RecordingConsentSheet {
                    showRecording = true
                    recordingService.start()
                }
            }
            .alert("Rename Recording", isPresented: Binding(
                get: { sessionToRename != nil },
                set: { if !$0 { sessionToRename = nil } }
            )) {
                TextField("Meeting Title", text: $renameText)
                Button("Cancel", role: .cancel) {
                    sessionToRename = nil
                }
                Button("Save") {
                    let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let target = sessionToRename, !trimmed.isEmpty {
                        target.title = trimmed
                        try? modelContext.save()
                    }
                    sessionToRename = nil
                }
            }
            .sheet(isPresented: $showModelSetup) {
                ModelSetupView(downloadManager: downloadManager) {
                    showModelSetup = false
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(downloadManager: downloadManager)
            }
            .overlay {
                if let pipeline, pipeline.isProcessing {
                    ZStack {
                        Color.black.opacity(0.65).ignoresSafeArea()
                        ProcessingPipelineView(stage: pipeline.stage)
                            .padding(24)
                    }
                }
            }
        }
        .task {
            if pipeline == nil {
                pipeline = MeetingProcessingPipeline(downloadManager: downloadManager)
            }
            await recordingService.requestPermissionsIfNeeded()
            handlePendingQuickRecordIntent()
        }
        .onChange(of: coordinator.pendingStart) { _, _ in
            handlePendingQuickRecordIntent()
        }
        .onChange(of: coordinator.pendingStop) { _, _ in
            handlePendingQuickStopIntent()
        }
    }

    // MARK: - Ambient Backdrop

    private var ambientBackdrop: some View {
        ZStack {
            // Top-left subtle teal glow
            Circle()
                .fill(
                    RadialGradient(
                        colors: [VinxaTheme.teal.opacity(0.18), Color.clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 160
                    )
                )
                .frame(width: 280, height: 280)
                .blur(radius: 60)
                .offset(x: -80, y: -200)

            // Bottom thumb-zone glow (Teal + Violet)
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            VinxaTheme.violet.opacity(0.24),
                            VinxaTheme.teal.opacity(0.18),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 160
                    )
                )
                .frame(width: 280, height: 240)
                .blur(radius: 50)
                .offset(y: 260)
        }
        .clipped()
        .allowsHitTesting(false)
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("Vinxa")
                        .font(.system(size: 28, weight: .bold, design: .default))
                        .tracking(-0.8)
                        .foregroundStyle(VinxaTheme.textPrimary)

                    // iOS 18 Glass badge
                    Text("iOS 18")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(VinxaTheme.teal)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(VinxaTheme.teal.opacity(0.12), in: Capsule())
                        .overlay(Capsule().stroke(VinxaTheme.teal.opacity(0.25), lineWidth: 0.8))
                }

                Text("Saved Sessions · \(sessions.count) recordings")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(VinxaTheme.textSecondary)
            }

            Spacer()

            HStack(spacing: 10) {
                // Dedicated Teams Bot Listener page
                NavigationLink(destination: TeamsBotView()) {
                    Image(systemName: "video.badge.waveform")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(VinxaTheme.teal)
                        .frame(width: 36, height: 36)
                        .background(VinxaTheme.teal.opacity(0.12))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(VinxaTheme.teal.opacity(0.28), lineWidth: 1))
                }

                // Search toggle icon button
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        isSearchActive.toggle()
                        if !isSearchActive { searchText = "" }
                    }
                } label: {
                    Image(systemName: isSearchActive ? "xmark" : "magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.06))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 1))
                }

                // Settings button
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.06))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14))
                .foregroundStyle(VinxaTheme.textMuted)

            TextField("Search sessions or transcripts…", text: $searchText)
                .font(.system(size: 14))
                .foregroundStyle(VinxaTheme.textPrimary)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(VinxaTheme.textMuted)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(VinxaTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(VinxaTheme.cardBorder, lineWidth: 1))
    }

    // MARK: - Sessions List

    private var sessionList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(filteredSessions) { session in
                    NavigationLink(destination: NotesView(session: session)) {
                        FigmaSessionCard(session: session)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            startRenaming(session)
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }

                        Button(role: .destructive) {
                            deleteSession(session)
                        } label: {
                            Label("Delete Session", systemImage: "trash")
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 18) {
            Spacer()

            VinxaLogoView(size: 96, glow: .intense)
                .padding(.bottom, 8)

            VStack(spacing: 6) {
                Text("No recordings yet")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(VinxaTheme.textPrimary)

                Text("Tap Record below to capture and transcribe your first meeting.")
                    .font(.system(size: 13.5))
                    .foregroundStyle(VinxaTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }

            Spacer()
            Spacer()
        }
    }

    // MARK: - Figma Thumb-Reach Record Button

    private var thumbZoneRecordButton: some View {
        VStack(spacing: 7) {
            Button {
                if recordingService.permissionError != nil {
                    showPermissionAlert = true
                } else {
                    let settings = AppSettings.shared
                    if settings.alwaysAskBeforeRecording || !settings.hasAcceptedRecordingConsent {
                        showRecordingConsent = true
                    } else {
                        showRecording = true
                        recordingService.start()
                    }
                }
            } label: {
                // 84pt height with 1.2pt iridescent border and glowing card
                ZStack {
                    // Outer iridescent gradient border
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(VinxaTheme.recordButtonBorder)
                        .shadow(color: Color.black.opacity(0.75), radius: 24, x: 0, y: 12)
                        .shadow(color: VinxaTheme.teal.opacity(0.28), radius: 20, x: 0, y: 0)

                    // Inner dark card fill
                    RoundedRectangle(cornerRadius: 26.8, style: .continuous)
                        .fill(VinxaTheme.recordButtonInterior)
                        .padding(1.2)
                        .overlay(
                            // Subtle radial shimmer
                            RoundedRectangle(cornerRadius: 26.8)
                                .fill(
                                    RadialGradient(
                                        colors: [VinxaTheme.teal.opacity(0.18), Color.clear],
                                        center: .leading,
                                        startRadius: 0,
                                        endRadius: 180
                                    )
                                )
                                .padding(1.2)
                        )

                    // Content: Left Logo + Record text, Right Mic trigger
                    HStack(spacing: 14) {
                        // Morphed Logo Badge
                        ZStack {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 15)
                                        .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
                                )
                                .frame(width: 46, height: 46)

                            VinxaLogoView(size: 32, glow: .none)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Record")
                                .font(.system(size: 19, weight: .semibold))
                                .tracking(-0.3)
                                .foregroundStyle(VinxaTheme.textPrimary)

                            Text("Tap to transcribe live")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(VinxaTheme.textTeal.opacity(0.85))
                        }

                        Spacer()

                        // Circular Mic Trigger
                        ZStack {
                            Circle()
                                .fill(VinxaTheme.micPillGradient)
                                .frame(width: 44, height: 44)
                                .shadow(color: VinxaTheme.teal.opacity(0.45), radius: 10, x: 0, y: 0)

                            Image(systemName: "mic.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(Color(hex: "05080F"))
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .frame(height: 84)
            }
            .buttonStyle(SquishButtonStyle())
            .alert("Permission Required", isPresented: $showPermissionAlert) {
                Button("Open Settings") { openSettings() }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text(recordingService.permissionError ?? "")
            }

            Text("One-handed thumb zone · On-device Neural Engine")
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(VinxaTheme.textMuted)

            #if DEBUG
            Button {
                runSampleAudioTest()
            } label: {
                Label("Test Sample Audio", systemImage: "waveform.badge.magnifyingglass")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(VinxaTheme.textTeal)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(VinxaTheme.teal.opacity(0.12))
                    .clipShape(Capsule())
            }
            .padding(.top, 4)
            #endif
        }
    }

    // MARK: - Actions

    private func saveSession(lines: [TranscriptLine], duration: TimeInterval) {
        let baseTitle = Session.defaultTitle(for: Date())
        let title = AppSettings.shared.captureMode == .enterpriseMeeting
            ? "[Enterprise] \(baseTitle)"
            : baseTitle
        let session = Session(
            title: title,
            createdAt: Date(),
            duration: duration,
            lines: lines,
            censorModeRaw: AppSettings.shared.censorMode.rawValue
        )
        modelContext.insert(session)
        try? modelContext.save()
    }

    private func handlePendingQuickRecordIntent() {
        guard coordinator.pendingStart else { return }
        coordinator.consumeStart()
        guard recordingService.permissionError == nil else {
            showPermissionAlert = true
            return
        }
        if !recordingService.isRecording {
            showRecording = true
            recordingService.start()
        }
    }

    private func handlePendingQuickStopIntent() {
        guard coordinator.pendingStop else { return }
        coordinator.consumeStop()
        if recordingService.isRecording {
            let result = recordingService.stop()
            saveSession(lines: result.lines, duration: result.duration)
            showRecording = false
        }
    }

    private func startRenaming(_ session: Session) {
        sessionToRename = session
        renameText = session.title
    }

    private func deleteSession(_ session: Session) {
        withAnimation {
            modelContext.delete(session)
            try? modelContext.save()
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    #if DEBUG
    private func runSampleAudioTest() {
        guard downloadManager.areAllModelsReady else {
            showModelSetup = true
            return
        }
        guard let pipeline,
              let sampleURL = Bundle.main.url(forResource: "sample_meeting", withExtension: "wav") else {
            print("❌ sample_meeting.wav not found in app bundle")
            return
        }

        Task {
            do {
                let session = Session(
                    title: "Sample Meeting Test",
                    censorModeRaw: AppSettings.shared.censorMode.rawValue
                )
                modelContext.insert(session)
                try await pipeline.processAndSave(
                    audioURL: sampleURL,
                    into: session,
                    modelContext: modelContext
                )
                print("✅ Saved sample session with \(session.lines.count) segments")
            } catch {
                print("❌ Sample pipeline failed: \(error.localizedDescription)")
            }
        }
    }
    #endif
}

// MARK: - Figma Session Card Component

private struct FigmaSessionCard: View {
    let session: Session

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(session.title)
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(VinxaTheme.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(session.createdAt, format: .dateTime.day().month().year())
                        .font(.system(size: 12))
                        .foregroundStyle(VinxaTheme.textSecondary)

                    Text("•")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.25))

                    let speakerCount = countSpeakers(in: session.lines)
                    Text("\(speakerCount) speaker\(speakerCount == 1 ? "" : "s")")
                        .font(.system(size: 12))
                        .foregroundStyle(VinxaTheme.textSecondary)

                    if session.censorMode != .off {
                        Text("Clean: \(session.censorMode.shortLabel)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(VinxaTheme.teal)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(VinxaTheme.teal.opacity(0.1), in: Capsule())
                    }
                }
            }

            Spacer()

            // Monospaced Teal Duration Badge
            Text(TimeFormat.mmss(session.duration))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(VinxaTheme.textTeal)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(VinxaTheme.teal.opacity(0.08))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(VinxaTheme.teal.opacity(0.2), lineWidth: 1))

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.25))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(VinxaTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(VinxaTheme.cardBorder, lineWidth: 1)
        )
    }

    private func countSpeakers(in lines: [TranscriptLine]) -> Int {
        let set = Set(lines.compactMap { $0.speaker })
        return max(1, set.count)
    }
}

// MARK: - Tactile Press Button Style

struct SquishButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Permission Banner

private struct PermissionBanner: View {
    let message: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
            Spacer()
            Button("Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.caption.weight(.semibold))
        }
        .padding(12)
        .background(.bar, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

#Preview {
    HomeView()
        .modelContainer(for: Session.self, inMemory: true)
}

// HomeView.swift
// Coastal Scrapbook Home Screen — empty beach-chair state, session cards, and torn-paper Record card.

import SwiftUI
import SwiftData

struct HomeView: View {
    var showsSettingsButton: Bool = true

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
                    .padding(.top, 10)
                    .padding(.bottom, 10)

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

                // Thumb-Reach Torn-Paper Record Card
                thumbZoneRecordButton
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 20)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ScrapbookBackground(showsLocalBadge: true)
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
                        Color.black.opacity(0.45).ignoresSafeArea()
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
            AzureSyncService.shared.attachModelContext(modelContext)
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

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                ZStack {
                    Text("Vinxa")
                        .font(AppTheme.displayFont(34))
                        .foregroundStyle(AppTheme.coralReef.opacity(0.55))
                        .offset(x: 1.5, y: 1.8)

                    Text("Vinxa")
                        .font(AppTheme.displayFont(34))
                        .foregroundStyle(AppTheme.inkPrimary)
                }

                Text("Saved Sessions • \(sessions.count) recordings")
                    .font(AppTheme.handFont(16))
                    .foregroundStyle(AppTheme.inkSecondary)
            }

            Spacer()

            HStack(spacing: 12) {
                // Teams Bot Listener link
                NavigationLink(destination: TeamsBotView()) {
                    Image(systemName: "video.badge.waveform")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(AppTheme.deepOcean)
                        .frame(width: 36, height: 36)
                }

                // Search toggle icon button
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        isSearchActive.toggle()
                        if !isSearchActive { searchText = "" }
                    }
                } label: {
                    Image(systemName: isSearchActive ? "xmark" : "magnifyingglass")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(AppTheme.inkPrimary)
                        .frame(width: 36, height: 36)
                }

                if showsSettingsButton {
                    // Settings button
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(AppTheme.inkPrimary)
                            .frame(width: 36, height: 36)
                    }
                }
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14))
                .foregroundStyle(AppTheme.inkSecondary)

            TextField("Search sessions or transcripts…", text: $searchText)
                .font(AppTheme.handFont(16))
                .foregroundStyle(AppTheme.inkPrimary)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(AppTheme.inkSecondary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .inkBorder(cornerRadius: 14, lineWidth: 1.4, fillColor: AppTheme.paperCard.opacity(0.9))
    }

    // MARK: - Sessions List

    private var sessionList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(filteredSessions) { session in
                    NavigationLink(destination: NotesView(session: session)) {
                        ScrapbookSessionCard(session: session)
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
            .padding(.bottom, 20)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()

            Image("illustration_empty_chair")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 280, maxHeight: 240)
                .blendMode(.multiply)

            Text("No sessions saved yet.\nGrab some memories! 🌊")
                .font(AppTheme.handFont(22))
                .lineSpacing(3)
                .foregroundStyle(AppTheme.inkPrimary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()
        }
    }

    // MARK: - Torn-Paper Thumb-Reach Record Card

    private var thumbZoneRecordButton: some View {
        VStack(spacing: 10) {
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
                ZStack {
                    // Outer torn-paper strip backing
                    TornPaperShape(seed: 23, jagHeight: 3.0, stepWidth: 8.5)
                        .fill(Color(hex: "FBF8F1"))
                        .shadow(color: AppTheme.inkPrimary.opacity(0.2), radius: 5, x: 0, y: 3)

                    // Inner coastal gradient strip with hand-drawn ink border
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(AppTheme.recordCardGradient)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(AppTheme.inkPrimary, lineWidth: 1.6)
                        )
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)

                    HStack(spacing: 14) {
                        // Mini coastal emblem stamp
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(AppTheme.paperCard)
                                .frame(width: 54, height: 54)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(AppTheme.inkPrimary, lineWidth: 1.5)
                                )

                            Image("emblem_vinxa_coastal")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 44, height: 44)
                                .blendMode(.multiply)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            ZStack(alignment: .leading) {
                                Text("Record")
                                    .font(AppTheme.displayFont(24))
                                    .foregroundStyle(AppTheme.inkPrimary)
                                    .offset(x: 1, y: 1.2)

                                Text("Record")
                                    .font(AppTheme.displayFont(24))
                                    .foregroundStyle(AppTheme.coralReef)
                            }

                            Text("Tap to transcribe live")
                                .font(AppTheme.handFont(16))
                                .foregroundStyle(AppTheme.inkPrimary)
                        }

                        Spacer()

                        // Coral watercolor circular mic button
                        ZStack {
                            Circle()
                                .fill(AppTheme.coralButtonGradient)
                                .frame(width: 60, height: 60)
                                .overlay(
                                    Circle()
                                        .stroke(AppTheme.inkPrimary, lineWidth: 1.8)
                                )
                                .shadow(color: AppTheme.inkPrimary.opacity(0.18), radius: 3, x: 0, y: 2)

                            Image(systemName: "mic.fill")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(AppTheme.inkPrimary)
                        }
                    }
                    .padding(.horizontal, 22)
                }
                .frame(height: 96)
            }
            .buttonStyle(SquishButtonStyle())
            .alert("Permission Required", isPresented: $showPermissionAlert) {
                Button("Open Settings") { openSettings() }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text(recordingService.permissionError ?? "")
            }

            #if DEBUG
            Button {
                runSampleAudioTest()
            } label: {
                Label("Test Sample Audio", systemImage: "waveform")
                    .font(AppTheme.handFont(15))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .inkCapsuleBorder(lineWidth: 1.4, fillColor: AppTheme.seaGlass.opacity(0.42))
            }
            .buttonStyle(SquishButtonStyle())
            #endif
        }
    }

    // MARK: - Actions

    private func saveSession(lines: [TranscriptLine], duration: TimeInterval) {
        let baseTitle = Session.defaultTitle(for: Date())
        let title = AppSettings.shared.captureMode == .enterpriseMeeting
            ? "[Enterprise] \(baseTitle)"
            : baseTitle
        let audioFileName = recordingService.consumeRecordedAudioFileName()
        let session = Session(
            title: title,
            createdAt: Date(),
            duration: duration,
            lines: lines,
            censorModeRaw: AppSettings.shared.censorMode.rawValue,
            audioFileName: audioFileName,
            syncStatusRaw: SyncStatus.pending.rawValue
        )
        modelContext.insert(session)
        try? modelContext.save()
        Task {
            await AzureSyncService.shared.syncSession(session, context: modelContext)
        }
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
        let sessionId = session.id
        let audioURL = session.audioFileURL
        withAnimation {
            modelContext.delete(session)
            try? modelContext.save()
        }
        if let audioURL {
            try? FileManager.default.removeItem(at: audioURL)
        }
        Task {
            await AzureSyncService.shared.deleteRemoteSession(sessionId: sessionId)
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

// MARK: - Scrapbook Session Card Component

private struct ScrapbookSessionCard: View {
    let session: Session

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.title)
                    .font(AppTheme.handFont(18))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(session.createdAt, format: .dateTime.day().month().year())
                        .font(AppTheme.handFont(14))
                        .foregroundStyle(AppTheme.inkSecondary)

                    Text("•")
                        .font(.system(size: 10))
                        .foregroundStyle(AppTheme.inkMuted)

                    let speakerCount = countSpeakers(in: session.lines)
                    Text("\(speakerCount) speaker\(speakerCount == 1 ? "" : "s")")
                        .font(AppTheme.handFont(14))
                        .foregroundStyle(AppTheme.inkSecondary)
                }

                if session.censorMode != .off || AzureSyncService.shared.isKeyUnlocked || session.syncStatus == .synced {
                    HStack(spacing: 6) {
                        if session.censorMode != .off {
                            Text("Censor: \(session.censorMode.shortLabel)")
                                .font(AppTheme.handFont(11.5))
                                .foregroundStyle(AppTheme.deepOcean)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .inkCapsuleBorder(lineWidth: 1, fillColor: AppTheme.seaGlass.opacity(0.35))
                        }

                        if AzureSyncService.shared.isKeyUnlocked || session.syncStatus == .synced {
                            Text(session.syncStatus.label)
                                .font(AppTheme.handFont(11.5))
                                .foregroundStyle(session.syncStatus == .synced ? AppTheme.deepOcean : AppTheme.coralReef)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .inkCapsuleBorder(
                                    lineWidth: 1,
                                    fillColor: (session.syncStatus == .synced ? AppTheme.seaGlass : AppTheme.coralReef).opacity(0.28)
                                )
                        }
                    }
                    .padding(.top, 2)
                }
            }

            Spacer()

            Text(TimeFormat.mmss(session.duration))
                .font(AppTheme.monoFont(12))
                .foregroundStyle(AppTheme.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .inkCapsuleBorder(lineWidth: 1.1, fillColor: AppTheme.seaGlass.opacity(0.35))

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AppTheme.inkSecondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .inkBorder(cornerRadius: 16, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.88))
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
                .foregroundStyle(AppTheme.coralReef)
            Text(message)
                .font(AppTheme.handFont(14))
                .foregroundStyle(AppTheme.inkPrimary)
            Spacer()
            Button("Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(AppTheme.handFont(14))
            .foregroundStyle(AppTheme.deepOcean)
        }
        .padding(12)
        .inkBorder(cornerRadius: 12, lineWidth: 1.3, fillColor: AppTheme.paperCard.opacity(0.95))
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

#Preview {
    HomeView()
        .modelContainer(for: Session.self, inMemory: true)
}

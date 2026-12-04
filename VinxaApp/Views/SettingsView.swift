// SettingsView.swift
// AI & Model Settings — Coastal Scrapbook aesthetic matching Setting.png.

import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Bindable var downloadManager: ModelDownloadManager
    var isEmbeddedInTab: Bool = false
    @Bindable var settings = AppSettings.shared
    @State private var syncService = AzureSyncService.shared
    @State private var syncPIN = ""
    @State private var isUnlockingKey = false
    @State private var syncStatusMessage: String?

    @State private var storageError: String?
    @State private var showAuthSheet = false
    @State private var authManager = AuthManager()

    var body: some View {
        NavigationStack {
            ZStack {
                ScrapbookBackground(showsLocalBadge: true)

                VStack(spacing: 0) {
                    settingsHeader
                        .padding(.horizontal, 20)
                        .padding(.top, 14)
                        .padding(.bottom, 10)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            azureSyncSection
                            recordingPrivacySection
                            transcriptionSection
                            summarizationSection
                            modelsSection
                            accountSection
                            enterpriseCleanModeSection
                            quickTriggersSection
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 6)
                        .padding(.bottom, 64)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAuthSheet) {
                AuthView(authManager: authManager) {
                    showAuthSheet = false
                }
            }
            .alert("Storage Error", isPresented: .constant(storageError != nil)) {
                Button("OK") { storageError = nil }
            } message: {
                Text(storageError ?? "")
            }
            .onChange(of: settings.selectedWhisperModel) { _, _ in
                downloadManager.checkModelStatus()
            }
            .onChange(of: settings.selectedLLMModel) { _, _ in
                downloadManager.checkModelStatus()
            }
        }
    }

    // MARK: - Top Header

    private var settingsHeader: some View {
        ZStack {
            VStack(spacing: 3) {
                Text("AI & Model Settings")
                    .font(AppTheme.displayFont(22, bold: true))
                    .foregroundStyle(AppTheme.inkPrimary)

                Capsule()
                    .fill(AppTheme.inkPrimary)
                    .frame(width: 190, height: 2)
            }

            if !isEmbeddedInTab {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Text("Done")
                            .font(AppTheme.handFont(17))
                            .foregroundStyle(AppTheme.paperCard)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppTheme.inkPrimary.opacity(0.88))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(AppTheme.inkPrimary, lineWidth: 1.4)
                            )
                    }
                    .buttonStyle(SquishButtonStyle())
                }
            }
        }
    }

    // MARK: - Recording Consent

    private var recordingPrivacySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("RECORDING CONSENT", icon: "leaf")

            Toggle(isOn: $settings.alwaysAskBeforeRecording) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Always ask before recording")
                        .font(AppTheme.handFont(18))
                        .foregroundStyle(AppTheme.inkPrimary)
                    Text("Show participant consent reminder before starting mic capture")
                        .font(AppTheme.handFont(13.5))
                        .foregroundStyle(AppTheme.inkSecondary)
                }
            }
            .tint(AppTheme.seaGlass)
            .padding(14)
            .inkBorder(cornerRadius: 12, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.88))
        }
    }

    // MARK: - Transcription Engine

    private var transcriptionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("TRANSCRIPTION ENGINE", icon: "water.waves")

            VStack(spacing: 0) {
                ForEach(Array(TranscriptionEngine.allCases.enumerated()), id: \.element.id) { idx, engine in
                    if idx > 0 {
                        Rectangle()
                            .fill(AppTheme.inkPrimary.opacity(0.25))
                            .frame(height: 1)
                            .padding(.horizontal, 12)
                    }
                    radioRow(
                        title: engine.title,
                        subtitle: engine.subtitle,
                        isSelected: settings.transcriptionEngine == engine
                    ) {
                        settings.transcriptionEngine = engine
                    }
                }
            }
            .inkBorder(cornerRadius: 12, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.88))
        }
    }

    // MARK: - Summarization Engine

    private var summarizationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("SUMMARIZATION ENGINE", icon: "star")

            VStack(spacing: 0) {
                ForEach(Array(SummarizationEngine.allCases.enumerated()), id: \.element.id) { idx, engine in
                    if idx > 0 {
                        Rectangle()
                            .fill(AppTheme.inkPrimary.opacity(0.25))
                            .frame(height: 1)
                            .padding(.horizontal, 12)
                    }
                    radioRow(
                        title: engine.title,
                        subtitle: engine.subtitle,
                        isSelected: settings.summarizationEngine == engine
                    ) {
                        settings.summarizationEngine = engine
                    }
                }
            }
            .inkBorder(cornerRadius: 12, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.88))
        }
    }

    // MARK: - On-Device Models & Storage

    private var modelsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("ON-DEVICE MODELS", icon: "gearshape.2")

            // WhisperKit Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Whisper Model")
                        .font(AppTheme.handFont(18))
                        .foregroundStyle(AppTheme.inkPrimary)
                    Spacer()
                    Picker("Whisper Model", selection: $settings.selectedWhisperModel) {
                        ForEach(WhisperModelOption.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .tint(AppTheme.deepOcean)
                }

                Text(settings.selectedWhisperModel.sizeLabel)
                    .font(AppTheme.handFont(14))
                    .foregroundStyle(AppTheme.inkSecondary)

                modelActionRow(
                    status: downloadManager.whisperStatus,
                    diskSize: downloadManager.directorySizeString(for: downloadManager.whisperModelDirectory),
                    onDownload: { Task { await downloadManager.downloadWhisperOnly() } },
                    onCancel: { downloadManager.cancelDownloads() },
                    onDelete: {
                        do { try downloadManager.deleteWhisperModel() }
                        catch { storageError = error.localizedDescription }
                    }
                )
            }
            .padding(14)
            .inkBorder(cornerRadius: 12, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.88))

            // MLX LLM Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Local LLM")
                        .font(AppTheme.handFont(18))
                        .foregroundStyle(AppTheme.inkPrimary)
                    Spacer()
                    Picker("Local LLM", selection: $settings.selectedLLMModel) {
                        ForEach(LLMModelOption.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .tint(AppTheme.deepOcean)
                }

                Text(settings.selectedLLMModel.sizeLabel)
                    .font(AppTheme.handFont(14))
                    .foregroundStyle(AppTheme.inkSecondary)

                modelActionRow(
                    status: downloadManager.llmStatus,
                    diskSize: downloadManager.directorySizeString(for: downloadManager.llmModelDirectory),
                    onDownload: { Task { await downloadManager.downloadLLMOnly() } },
                    onCancel: { downloadManager.cancelDownloads() },
                    onDelete: {
                        do { try downloadManager.deleteLLMModel() }
                        catch { storageError = error.localizedDescription }
                    }
                )
            }
            .padding(14)
            .inkBorder(cornerRadius: 12, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.88))

            // Bulk Actions
            VStack(spacing: 10) {
                if !downloadManager.areAllModelsReady {
                    Button {
                        Task { await downloadManager.downloadModels() }
                    } label: {
                        Text("Download All Missing")
                            .font(AppTheme.handFont(18))
                    }
                    .buttonStyle(TornPaperButtonStyle(stripColor: AppTheme.seaGlass, seed: 29, height: 50))
                    .disabled(downloadManager.whisperStatus.isDownloading || downloadManager.llmStatus.isDownloading)
                }

                if downloadManager.whisperStatus.isReady || downloadManager.llmStatus.isReady {
                    Button(role: .destructive) {
                        do { try downloadManager.deleteModels() }
                        catch { storageError = error.localizedDescription }
                    } label: {
                        Text("Delete All Models")
                            .font(AppTheme.handFont(18))
                    }
                    .buttonStyle(TornPaperButtonStyle(stripColor: AppTheme.coralReef, seed: 31, height: 50))
                }
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Account & Privacy

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("ACCOUNT", icon: "person.crop.circle")

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(AppTheme.seaGlass.opacity(0.35))
                        .frame(width: 40, height: 40)
                        .overlay(Circle().stroke(AppTheme.inkPrimary, lineWidth: 1.3))
                    Image(systemName: settings.authMode == .guest ? "person.fill.questionmark" : "person.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AppTheme.inkPrimary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(accountTitle)
                        .font(AppTheme.handFont(17))
                        .foregroundStyle(AppTheme.inkPrimary)

                    Text(accountSubtitle)
                        .font(AppTheme.handFont(13.5))
                        .foregroundStyle(AppTheme.inkSecondary)
                }

                Spacer()

                if settings.authMode == .guest || settings.authMode == .none {
                    Button("Sign In") {
                        showAuthSheet = true
                    }
                    .font(AppTheme.handFont(15))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .inkCapsuleBorder(lineWidth: 1.3, fillColor: AppTheme.seaGlass.opacity(0.5))
                } else {
                    Button("Sign Out") {
                        authManager.signOut()
                        dismiss()
                    }
                    .font(AppTheme.handFont(15))
                    .foregroundStyle(AppTheme.coralReef)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .inkCapsuleBorder(lineWidth: 1.3, fillColor: AppTheme.coralReef.opacity(0.18))
                }
            }
            .padding(14)
            .inkBorder(cornerRadius: 12, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.88))
        }
    }

    private var accountTitle: String {
        switch settings.authMode {
        case .apple, .google:
            return settings.userDisplayName ?? "Signed In"
        case .guest:
            return "Guest Mode"
        case .none:
            return "Not Signed In"
        }
    }

    private var accountSubtitle: String {
        switch settings.authMode {
        case .apple:
            return settings.userEmail ?? "Signed in with Apple"
        case .google:
            return settings.userEmail ?? "Signed in with Google"
        case .guest, .none:
            return "Recordings stay 100% local on your iPhone"
        }
    }

    // MARK: - Enterprise Clean Mode

    private var azureSyncSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("AZURE CLOUD SYNC & E2EE", icon: "lock.icloud.fill")

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(syncService.isKeyUnlocked ? "Master Key Unlocked" : "E2EE Key Locked")
                        .font(AppTheme.handFont(17))
                        .foregroundStyle(syncService.isKeyUnlocked ? AppTheme.deepOcean : AppTheme.inkPrimary)

                    Spacer()

                    Text(syncService.isOnline ? "Online" : "Offline")
                        .font(AppTheme.handFont(12))
                        .foregroundStyle(syncService.isOnline ? AppTheme.deepOcean : AppTheme.coralReef)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .inkCapsuleBorder(
                            lineWidth: 1.1,
                            fillColor: (syncService.isOnline ? AppTheme.seaGlass : AppTheme.coralReef).opacity(0.35)
                        )
                }

                TextField("Azure API Base URL (e.g. https://...)", text: $settings.azureSyncBaseURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(AppTheme.monoFont(12))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(10)
                    .inkBorder(cornerRadius: 10, lineWidth: 1.1, fillColor: AppTheme.paperBase.opacity(0.65))

                TextField("Account ID (e.g. Ansh)", text: $settings.azureAccountId)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(AppTheme.handFont(15))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(10)
                    .inkBorder(cornerRadius: 10, lineWidth: 1.1, fillColor: AppTheme.paperBase.opacity(0.65))

                SecureField("Sync PIN (wraps Master Key locally)", text: $syncPIN)
                    .font(AppTheme.handFont(15))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(10)
                    .inkBorder(cornerRadius: 10, lineWidth: 1.1, fillColor: AppTheme.paperBase.opacity(0.65))

                HStack(spacing: 10) {
                    Button {
                        Task {
                            isUnlockingKey = true
                            syncStatusMessage = nil
                            defer { isUnlockingKey = false }
                            do {
                                try await syncService.setupOrUnlockKey(
                                    accountId: settings.azureAccountId,
                                    pin: syncPIN
                                )
                                syncStatusMessage = "E2EE key ready."
                            } catch {
                                syncStatusMessage = error.localizedDescription
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isUnlockingKey { ProgressView().tint(AppTheme.inkPrimary) }
                            Text(syncService.isKeyUnlocked ? "Re-Wrap / Unlock" : "Initialize / Unlock E2EE Key")
                        }
                        .font(AppTheme.handFont(14))
                        .foregroundStyle(AppTheme.inkPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .inkBorder(cornerRadius: 10, lineWidth: 1.4, fillColor: AppTheme.seaGlass.opacity(0.75))
                    }
                    .disabled(isUnlockingKey || settings.azureAccountId.isEmpty || syncPIN.isEmpty)

                    Button {
                        Task {
                            await syncService.syncAllPending(context: modelContext)
                        }
                    } label: {
                        Text(syncService.isSyncing ? "Syncing…" : "Sync Now")
                            .font(AppTheme.handFont(14))
                            .foregroundStyle(AppTheme.deepOcean)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .inkBorder(cornerRadius: 10, lineWidth: 1.4, fillColor: AppTheme.paperCard.opacity(0.92))
                    }
                    .disabled(!syncService.isKeyUnlocked || syncService.isSyncing)
                }

                if let msg = syncStatusMessage ?? syncService.lastSyncError {
                    Text(msg)
                        .font(AppTheme.handFont(13))
                        .foregroundStyle(msg.contains("ready") ? AppTheme.deepOcean : AppTheme.coralReef)
                }
            }
            .padding(14)
            .inkBorder(cornerRadius: 12, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.88))
        }
    }

    private var enterpriseCleanModeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("ENTERPRISE CLEAN MODE", icon: "shield.checkered")

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Censor Style")
                        .font(AppTheme.handFont(17))
                        .foregroundStyle(AppTheme.inkPrimary)

                    Picker("Censor Style", selection: $settings.censorMode) {
                        ForEach(CensorMode.allCases) { mode in
                            Text(mode.shortLabel).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text("Filters profanity in live captions, saved notes, and PDF exports.")
                        .font(AppTheme.handFont(13.5))
                        .foregroundStyle(AppTheme.inkSecondary)
                }

                Rectangle()
                    .fill(AppTheme.inkPrimary.opacity(0.2))
                    .frame(height: 1)

                Toggle(isOn: $settings.executiveRewriteEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Professional CRM Rewrite")
                            .font(AppTheme.handFont(17))
                            .foregroundStyle(AppTheme.inkPrimary)
                        Text("Neutralizes profanity & heated slang into executive business language in AI summaries")
                            .font(AppTheme.handFont(13))
                            .foregroundStyle(AppTheme.inkSecondary)
                    }
                }
                .tint(AppTheme.seaGlass)
            }
            .padding(14)
            .inkBorder(cornerRadius: 12, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.88))
        }
    }

    // MARK: - Quick Triggers

    private var quickTriggersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("QUICK TRIGGERS (BACK TAP & ACTION BUTTON)", icon: "hand.tap")

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Capture Mode")
                        .font(AppTheme.handFont(17))
                        .foregroundStyle(AppTheme.inkPrimary)

                    Picker("Capture Mode", selection: $settings.captureMode) {
                        ForEach(CaptureMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(settings.captureMode.subtitle)
                        .font(AppTheme.handFont(13.5))
                        .foregroundStyle(AppTheme.inkSecondary)
                }

                Rectangle()
                    .fill(AppTheme.inkPrimary.opacity(0.2))
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Bind Back Tap in 3 Steps")
                        .font(AppTheme.handFont(17))
                        .foregroundStyle(AppTheme.inkPrimary)

                    quickStepRow(number: "1", text: "Open iOS Settings → Accessibility → Touch → Back Tap")
                    quickStepRow(number: "2", text: "Choose Double Tap → Start Vinxa Recording")
                    quickStepRow(number: "3", text: "Choose Triple Tap → Stop Vinxa Recording")
                }

                Button {
                    if let url = URL(string: "shortcuts://") {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("Open Shortcuts App", systemImage: "square.grid.2x2.fill")
                        .font(AppTheme.handFont(16))
                }
                .buttonStyle(TornPaperButtonStyle(stripColor: AppTheme.steelSky, seed: 37, height: 48))
            }
            .padding(14)
            .inkBorder(cornerRadius: 12, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.88))
        }
    }

    private func quickStepRow(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(number)
                .font(AppTheme.monoFont(11))
                .foregroundStyle(AppTheme.inkPrimary)
                .frame(width: 20, height: 20)
                .background(AppTheme.seaGlass.opacity(0.6))
                .clipShape(Circle())
                .overlay(Circle().stroke(AppTheme.inkPrimary, lineWidth: 1))

            Text(text)
                .font(AppTheme.handFont(14))
                .foregroundStyle(AppTheme.inkSecondary)
        }
    }

    // MARK: - Reusable Components

    private func sectionHeader(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AppTheme.inkPrimary)
            Text(title)
                .font(AppTheme.handFont(15))
                .tracking(0.6)
                .foregroundStyle(AppTheme.inkPrimary)
        }
    }

    private func radioRow(
        title: String,
        subtitle: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(AppTheme.handFont(17.5))
                        .foregroundStyle(AppTheme.inkPrimary)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(AppTheme.handFont(13))
                            .foregroundStyle(AppTheme.inkSecondary)
                            .multilineTextAlignment(.leading)
                    }
                }

                Spacer()

                ZStack {
                    Circle()
                        .fill(isSelected ? AppTheme.steelSky.opacity(0.65) : Color.clear)
                        .frame(width: 24, height: 24)
                        .overlay(
                            Circle()
                                .stroke(AppTheme.inkPrimary, lineWidth: 1.4)
                        )

                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AppTheme.inkPrimary)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func modelActionRow(
        status: ModelDownloadStatus,
        diskSize: String?,
        onDownload: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) -> some View {
        switch status {
        case .notDownloaded:
            Button(action: onDownload) {
                Label("Download Model", systemImage: "arrow.down.circle.fill")
                    .font(AppTheme.handFont(15))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .inkCapsuleBorder(lineWidth: 1.3, fillColor: AppTheme.seaGlass.opacity(0.45))
            }

        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: progress)
                    .tint(AppTheme.deepOcean)
                HStack {
                    Text("Downloading… \(Int(progress * 100))%")
                        .font(AppTheme.monoFont(11))
                        .foregroundStyle(AppTheme.deepOcean)
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .font(AppTheme.handFont(14))
                        .foregroundStyle(AppTheme.inkSecondary)
                }
            }

        case .ready:
            HStack {
                Label(
                    diskSize.map { "Downloaded (\($0))" } ?? "Ready",
                    systemImage: "checkmark"
                )
                .font(AppTheme.handFont(15))
                .foregroundStyle(AppTheme.leafGreen)

                Spacer()

                Button(role: .destructive, action: onDelete) {
                    VStack(spacing: 2) {
                        Image(systemName: "trash.fill")
                            .font(.system(size: 15))
                        Text("Delete")
                            .font(AppTheme.handFont(12.5))
                    }
                    .foregroundStyle(AppTheme.coralReef)
                }
            }

        case .error(let msg):
            VStack(alignment: .leading, spacing: 6) {
                Text(msg)
                    .font(AppTheme.handFont(13))
                    .foregroundStyle(AppTheme.coralReef)
                Button("Retry Download", action: onDownload)
                    .font(AppTheme.handFont(14.5))
                    .foregroundStyle(AppTheme.deepOcean)
            }
        }
    }
}

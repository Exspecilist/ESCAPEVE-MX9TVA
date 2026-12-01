// SettingsView.swift
// Configure AI engines (On-Device vs Live Cloud), select model variants, and download/delete models.

import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var downloadManager: ModelDownloadManager
    @Bindable var settings = AppSettings.shared

    @State private var storageError: String?
    @State private var showAuthSheet = false
    @State private var authManager = AuthManager()

    var body: some View {
        NavigationStack {
            ZStack {
                VinxaTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        accountSection
                        enterpriseCleanModeSection
                        quickTriggersSection
                        recordingPrivacySection
                        transcriptionSection
                        summarizationSection
                        modelsSection
                    }
                    .padding(20)
                }
            }
            .sheet(isPresented: $showAuthSheet) {
                AuthView(authManager: authManager) {
                    showAuthSheet = false
                }
            }
            .navigationTitle("AI & Model Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundStyle(VinxaTheme.teal)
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

    // MARK: - Account & Privacy

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("ACCOUNT", icon: "person.crop.circle")

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(VinxaTheme.teal.opacity(0.14))
                        .frame(width: 40, height: 40)
                    Image(systemName: settings.authMode == .guest ? "person.fill.questionmark" : "person.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(VinxaTheme.teal)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(accountTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(VinxaTheme.textPrimary)

                    Text(accountSubtitle)
                        .font(.caption)
                        .foregroundStyle(VinxaTheme.textSecondary)
                }

                Spacer()

                if settings.authMode == .guest || settings.authMode == .none {
                    Button("Sign In") {
                        showAuthSheet = true
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(VinxaTheme.brandGradient)
                    .clipShape(Capsule())
                } else {
                    Button("Sign Out") {
                        authManager.signOut()
                        dismiss()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(VinxaTheme.recordingRed)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(VinxaTheme.recordingRed.opacity(0.12))
                    .clipShape(Capsule())
                }
            }
            .padding(16)
            .background(VinxaTheme.cardBackground)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(VinxaTheme.cardBorder, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16))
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

    private var enterpriseCleanModeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("ENTERPRISE CLEAN MODE", icon: "shield.checkered")

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Censor Style")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(VinxaTheme.textPrimary)

                    Picker("Censor Style", selection: $settings.censorMode) {
                        ForEach(CensorMode.allCases) { mode in
                            Text(mode.shortLabel).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text("Filters profanity in live captions, saved notes, and PDF exports.")
                        .font(.caption)
                        .foregroundStyle(VinxaTheme.textSecondary)
                }

                Divider()
                    .overlay(VinxaTheme.cardBorder)

                Toggle(isOn: $settings.executiveRewriteEnabled) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Professional CRM Rewrite")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(VinxaTheme.textPrimary)
                        Text("Neutralizes profanity & heated slang into executive business language in AI summaries")
                            .font(.caption)
                            .foregroundStyle(VinxaTheme.textSecondary)
                    }
                }
                .tint(VinxaTheme.teal)
            }
            .padding(16)
            .background(VinxaTheme.cardBackground)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(VinxaTheme.cardBorder, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private var quickTriggersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("QUICK TRIGGERS (BACK TAP & ACTION BUTTON)", icon: "hand.tap.fill")

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Capture Mode")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(VinxaTheme.textPrimary)

                    Picker("Capture Mode", selection: $settings.captureMode) {
                        ForEach(CaptureMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(settings.captureMode.subtitle)
                        .font(.caption)
                        .foregroundStyle(VinxaTheme.textSecondary)
                }

                Divider()
                    .overlay(VinxaTheme.cardBorder)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Bind Back Tap in 3 Steps")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(VinxaTheme.textPrimary)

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
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(VinxaTheme.brandGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(SquishButtonStyle())
            }
            .padding(16)
            .background(VinxaTheme.cardBackground)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(VinxaTheme.cardBorder, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private func quickStepRow(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(number)
                .font(.caption2.bold())
                .foregroundStyle(.black)
                .frame(width: 18, height: 18)
                .background(VinxaTheme.teal)
                .clipShape(Circle())

            Text(text)
                .font(.caption)
                .foregroundStyle(VinxaTheme.textSecondary)
        }
    }

    private var recordingPrivacySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("RECORDING CONSENT", icon: "hand.raised.fill")

            Toggle(isOn: $settings.alwaysAskBeforeRecording) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Always ask before recording")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(VinxaTheme.textPrimary)
                    Text("Show participant consent reminder before starting mic capture")
                        .font(.caption)
                        .foregroundStyle(VinxaTheme.textSecondary)
                }
            }
            .tint(VinxaTheme.teal)
            .padding(16)
            .background(VinxaTheme.cardBackground)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(VinxaTheme.cardBorder, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    // MARK: - Transcription Engine

    private var transcriptionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("TRANSCRIPTION ENGINE", icon: "waveform")

            VStack(spacing: 8) {
                ForEach(TranscriptionEngine.allCases) { engine in
                    optionRow(
                        title: engine.title,
                        subtitle: engine.subtitle,
                        isSelected: settings.transcriptionEngine == engine
                    ) {
                        settings.transcriptionEngine = engine
                    }
                }
            }
        }
    }

    // MARK: - Summarization Engine

    private var summarizationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("SUMMARIZATION ENGINE", icon: "sparkles")

            VStack(spacing: 8) {
                ForEach(SummarizationEngine.allCases) { engine in
                    optionRow(
                        title: engine.title,
                        subtitle: engine.subtitle,
                        isSelected: settings.summarizationEngine == engine
                    ) {
                        settings.summarizationEngine = engine
                    }
                }
            }
        }
    }

    // MARK: - On-Device Models & Storage

    private var modelsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("ON-DEVICE MODELS", icon: "cpu")

            // WhisperKit Card
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Whisper Model")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(VinxaTheme.textPrimary)
                    Spacer()
                    Picker("Whisper Model", selection: $settings.selectedWhisperModel) {
                        ForEach(WhisperModelOption.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .tint(VinxaTheme.teal)
                }

                Text(settings.selectedWhisperModel.sizeLabel)
                    .font(.caption)
                    .foregroundStyle(VinxaTheme.textSecondary)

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
            .padding(16)
            .background(VinxaTheme.cardBackground)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(VinxaTheme.cardBorder, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            // MLX LLM Card
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Local LLM")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(VinxaTheme.textPrimary)
                    Spacer()
                    Picker("Local LLM", selection: $settings.selectedLLMModel) {
                        ForEach(LLMModelOption.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .tint(VinxaTheme.teal)
                }

                Text(settings.selectedLLMModel.sizeLabel)
                    .font(.caption)
                    .foregroundStyle(VinxaTheme.textSecondary)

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
            .padding(16)
            .background(VinxaTheme.cardBackground)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(VinxaTheme.cardBorder, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            // Bulk Actions
            HStack(spacing: 12) {
                if !downloadManager.areAllModelsReady {
                    Button {
                        Task { await downloadManager.downloadModels() }
                    } label: {
                        Text("Download All Missing")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(VinxaTheme.brandGradient)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(downloadManager.whisperStatus.isDownloading || downloadManager.llmStatus.isDownloading)
                }

                if downloadManager.whisperStatus.isReady || downloadManager.llmStatus.isReady {
                    Button(role: .destructive) {
                        do { try downloadManager.deleteModels() }
                        catch { storageError = error.localizedDescription }
                    } label: {
                        Text("Delete All Models")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(VinxaTheme.recordingRed)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(VinxaTheme.recordingRed.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Reusable Components

    private func sectionHeader(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(VinxaTheme.teal)
            Text(title)
                .font(.caption.weight(.bold))
                .tracking(0.8)
                .foregroundStyle(VinxaTheme.textSecondary)
        }
    }

    private func optionRow(
        title: String,
        subtitle: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(VinxaTheme.textPrimary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(VinxaTheme.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? VinxaTheme.teal : VinxaTheme.textMuted)
            }
            .padding(14)
            .background(isSelected ? VinxaTheme.cardBackgroundHover : VinxaTheme.cardBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(isSelected ? VinxaTheme.teal.opacity(0.45) : VinxaTheme.cardBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))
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
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(VinxaTheme.teal)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(VinxaTheme.teal.opacity(0.14))
                    .clipShape(Capsule())
            }

        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: progress)
                    .tint(VinxaTheme.teal)
                HStack {
                    Text("Downloading… \(Int(progress * 100))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(VinxaTheme.textTeal)
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(VinxaTheme.textSecondary)
                }
            }

        case .ready:
            HStack {
                Label(
                    diskSize.map { "Downloaded (\($0))" } ?? "Ready",
                    systemImage: "checkmark.circle.fill"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(VinxaTheme.teal)

                Spacer()

                Button(role: .destructive, action: onDelete) {
                    Label("Delete", systemImage: "trash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(VinxaTheme.recordingRed)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(VinxaTheme.recordingRed.opacity(0.12))
                        .clipShape(Capsule())
                }
            }

        case .error(let msg):
            VStack(alignment: .leading, spacing: 6) {
                Text(msg)
                    .font(.caption2)
                    .foregroundStyle(VinxaTheme.recordingRed)
                Button("Retry Download", action: onDownload)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(VinxaTheme.teal)
            }
        }
    }
}

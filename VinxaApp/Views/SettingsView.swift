// SettingsView.swift
// Configure AI engines (On-Device vs Live Cloud), select model variants, and download/delete models.

import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var downloadManager: ModelDownloadManager
    @Bindable var settings = AppSettings.shared

    @State private var storageError: String?

    var body: some View {
        NavigationStack {
            ZStack {
                VinxaTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        transcriptionSection
                        summarizationSection
                        modelsSection
                    }
                    .padding(20)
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

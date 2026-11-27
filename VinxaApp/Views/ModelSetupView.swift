// ModelSetupView.swift
// First-time onboarding view for downloading WhisperKit & Llama 3.2 1B models on-demand.

import SwiftUI

struct ModelSetupView: View {
    @Bindable var downloadManager: ModelDownloadManager
    var onContinue: (() -> Void)? = nil

    @State private var deleteError: String?

    var body: some View {
        ZStack {
            VinxaTheme.background.ignoresSafeArea()

            VStack(spacing: 24) {
                headerSection

                VStack(spacing: 14) {
                    modelCard(
                        title: LocalModelKind.whisper.displayName,
                        subtitle: "On-device speech recognition & speaker turns",
                        sizeLabel: LocalModelKind.whisper.estimatedSizeLabel,
                        status: downloadManager.whisperStatus
                    )

                    modelCard(
                        title: LocalModelKind.llama.displayName,
                        subtitle: "4-bit quantized local meeting summarizer",
                        sizeLabel: LocalModelKind.llama.estimatedSizeLabel,
                        status: downloadManager.llmStatus
                    )
                }

                Spacer()

                actionSection
            }
            .padding(24)
        }
        .alert("Storage Error", isPresented: .constant(deleteError != nil)) {
            Button("OK") { deleteError = nil }
        } message: {
            Text(deleteError ?? "")
        }
    }

    // MARK: - Subviews

    private var headerSection: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(VinxaTheme.brandGradient.opacity(0.16))
                    .frame(width: 68, height: 68)
                Image(systemName: "cpu")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(VinxaTheme.brandGradient)
            }

            Text("On-Device AI Setup")
                .font(.title2.bold())
                .foregroundStyle(VinxaTheme.textPrimary)

            Text("Download models once to transcribe, diarize, and summarize meetings 100% offline with complete privacy.")
                .font(.subheadline)
                .foregroundStyle(VinxaTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 12)
    }

    private func modelCard(
        title: String,
        subtitle: String,
        sizeLabel: String,
        status: ModelDownloadStatus
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(VinxaTheme.textPrimary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(VinxaTheme.textSecondary)
                }

                Spacer()

                statusBadge(for: status, sizeLabel: sizeLabel)
            }

            if case .downloading(let progress) = status {
                VStack(alignment: .trailing, spacing: 4) {
                    ProgressView(value: progress)
                        .tint(VinxaTheme.teal)
                    Text("\(Int(progress * 100))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(VinxaTheme.textTeal)
                }
            } else if case .error(let message) = status {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(VinxaTheme.recordingRed)
            }
        }
        .padding(16)
        .background(VinxaTheme.cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(VinxaTheme.cardBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private func statusBadge(for status: ModelDownloadStatus, sizeLabel: String) -> some View {
        switch status {
        case .notDownloaded:
            Text(sizeLabel)
                .font(.caption.weight(.medium))
                .foregroundStyle(VinxaTheme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.06))
                .clipShape(Capsule())

        case .downloading:
            ProgressView()
                .tint(VinxaTheme.teal)

        case .ready:
            Label("Ready", systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(VinxaTheme.teal)

        case .error:
            Label("Failed", systemImage: "exclamationmark.triangle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(VinxaTheme.recordingRed)
        }
    }

    private var actionSection: some View {
        VStack(spacing: 12) {
            if downloadManager.areAllModelsReady {
                Button {
                    onContinue?()
                } label: {
                    Text("Continue")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(VinxaTheme.brandGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                Button(role: .destructive) {
                    do {
                        try downloadManager.deleteModels()
                    } catch {
                        deleteError = error.localizedDescription
                    }
                } label: {
                    Text("Delete Downloaded Models")
                        .font(.subheadline)
                        .foregroundStyle(VinxaTheme.textMuted)
                }
            } else if downloadManager.whisperStatus.isDownloading || downloadManager.llmStatus.isDownloading {
                Button {
                    downloadManager.cancelDownloads()
                } label: {
                    Text("Cancel Download")
                        .font(.headline)
                        .foregroundStyle(VinxaTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(VinxaTheme.cardBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(VinxaTheme.cardBorder, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            } else {
                Button {
                    Task {
                        await downloadManager.downloadModels()
                    }
                } label: {
                    Text("Download On-Device Models (~850 MB)")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(VinxaTheme.brandGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
        }
    }
}

// ProcessingPipelineView.swift
// Displays the sequential on-device AI processing stages to the user.

import SwiftUI

struct ProcessingPipelineView: View {
    let stage: PipelineStage

    private let steps: [(index: Int, title: String, icon: String)] = [
        (1, "Transcribe Audio (WhisperKit)", "waveform"),
        (2, "Identify Speakers", "person.2.wave.2"),
        (3, "Summarize Meeting (Llama 3.2 1B)", "sparkles")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                if case .completed = stage {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(VinxaTheme.teal)
                } else if case .failed = stage {
                    Image(systemName: "xmark.octagon.fill")
                        .font(.title2)
                        .foregroundStyle(VinxaTheme.recordingRed)
                } else {
                    ProgressView()
                        .tint(VinxaTheme.teal)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(stage.title)
                        .font(.headline)
                        .foregroundStyle(VinxaTheme.textPrimary)
                    Text(stage.subtitle)
                        .font(.caption)
                        .foregroundStyle(VinxaTheme.textSecondary)
                }

                Spacer()
            }

            Divider()
                .background(VinxaTheme.cardBorder)

            VStack(alignment: .leading, spacing: 12) {
                ForEach(steps, id: \.index) { step in
                    stepRow(step: step)
                }
            }
        }
        .padding(18)
        .background(VinxaTheme.cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(VinxaTheme.cardBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder
    private func stepRow(step: (index: Int, title: String, icon: String)) -> some View {
        let isCompleted = stage.stepIndex > step.index || stage == .completed
        let isCurrent = stage.stepIndex == step.index && stage != .completed

        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(
                        isCompleted ? VinxaTheme.teal.opacity(0.2) :
                        isCurrent ? VinxaTheme.violet.opacity(0.25) :
                        Color.white.opacity(0.06)
                    )
                    .frame(width: 28, height: 28)

                if isCompleted {
                    Image(systemName: "checkmark")
                        .font(.caption.bold())
                        .foregroundStyle(VinxaTheme.teal)
                } else {
                    Image(systemName: step.icon)
                        .font(.caption)
                        .foregroundStyle(isCurrent ? VinxaTheme.brightTeal : VinxaTheme.textMuted)
                }
            }

            Text(step.title)
                .font(.subheadline.weight(isCurrent ? .semibold : .regular))
                .foregroundStyle(
                    isCompleted || isCurrent ? VinxaTheme.textPrimary : VinxaTheme.textMuted
                )

            Spacer()

            if isCurrent {
                Text("Running")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(VinxaTheme.textTeal)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(VinxaTheme.teal.opacity(0.15))
                    .clipShape(Capsule())
            }
        }
    }
}

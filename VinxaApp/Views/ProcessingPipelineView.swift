// ProcessingPipelineView.swift
// Displays the sequential on-device AI processing stages — Coastal Scrapbook style.

import SwiftUI

struct ProcessingPipelineView: View {
    let stage: PipelineStage

    private let steps: [(index: Int, title: String, icon: String)] = [
        (1, "Transcribe Audio (WhisperKit)", "waveform"),
        (2, "Identify Speakers", "person.2.wave.2"),
        (3, "Summarize Meeting (Llama 3.2 1B)", "sparkles")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                if case .completed = stage {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(AppTheme.seaGlass)
                } else if case .failed = stage {
                    Image(systemName: "xmark.octagon.fill")
                        .font(.title2)
                        .foregroundStyle(AppTheme.coralReef)
                } else {
                    ProgressView()
                        .tint(AppTheme.seaGlass)
                        .scaleEffect(1.1)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(stage.title)
                        .font(AppTheme.handFont(20))
                        .foregroundStyle(AppTheme.inkPrimary)
                    Text(stage.subtitle)
                        .font(AppTheme.handFont(14))
                        .foregroundStyle(AppTheme.inkSecondary)
                }

                Spacer()
            }

            Rectangle()
                .fill(AppTheme.inkPrimary.opacity(0.3))
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 14) {
                ForEach(steps, id: \.index) { step in
                    stepRow(step: step)
                }
            }
        }
        .padding(20)
        .inkBorder(cornerRadius: 18, lineWidth: 1.7, fillColor: AppTheme.paperCard.opacity(0.96))
        .shadow(color: AppTheme.inkPrimary.opacity(0.18), radius: 12, x: 0, y: 6)
    }

    @ViewBuilder
    private func stepRow(step: (index: Int, title: String, icon: String)) -> some View {
        let isCompleted = stage.stepIndex > step.index || stage == .completed
        let isCurrent = stage.stepIndex == step.index && stage != .completed

        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(
                        isCompleted ? AppTheme.seaGlass.opacity(0.65) :
                        isCurrent ? AppTheme.steelSky.opacity(0.7) :
                        AppTheme.paperWarm.opacity(0.6)
                    )
                    .frame(width: 32, height: 32)
                    .overlay(
                        Circle()
                            .stroke(
                                isCompleted || isCurrent ? AppTheme.inkPrimary : AppTheme.inkMuted,
                                lineWidth: 1.3
                            )
                    )

                if isCompleted {
                    Image(systemName: "checkmark")
                        .font(.caption.bold())
                        .foregroundStyle(AppTheme.inkPrimary)
                } else {
                    Image(systemName: step.icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isCurrent ? AppTheme.inkPrimary : AppTheme.inkMuted)
                }
            }

            Text(step.title)
                .font(AppTheme.handFont(17))
                .foregroundStyle(
                    isCompleted || isCurrent ? AppTheme.inkPrimary : AppTheme.inkSecondary
                )

            Spacer()

            if isCurrent {
                Text("Running")
                    .font(AppTheme.handFont(13))
                    .foregroundStyle(AppTheme.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .inkCapsuleBorder(lineWidth: 1.1, fillColor: AppTheme.seaGlass.opacity(0.7))
            }
        }
    }
}

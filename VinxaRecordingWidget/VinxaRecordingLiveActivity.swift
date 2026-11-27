// VinxaRecordingLiveActivity.swift
// Lock Screen banner + compact Dynamic Island UI with audio-responsive waveform.

import ActivityKit
import SwiftUI
import WidgetKit

struct VinxaRecordingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingActivityAttributes.self) { context in
            // ── Lock Screen / Banner Live Activity ─────────────────────────
            lockScreenBanner(context: context)
                .activityBackgroundTint(Color(red: 0.02, green: 0.02, blue: 0.04))
        } dynamicIsland: { context in
            DynamicIsland {
                // ── Expanded Regions ───────────────────────────────────────
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        recordingDot(context: context)
                        Text("Vinxa")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 8) {
                        waveformBars(levels: context.state.waveformLevels, isActive: isActivelyRecording(context), maxHeight: 18)
                        Text(context.attributes.startDate, style: .timer)
                            .font(.system(.callout, design: .monospaced, weight: .semibold))
                            .foregroundStyle(vinxaTeal)
                            .monospacedDigit()
                            .fixedSize()
                    }
                }

                DynamicIslandExpandedRegion(.center) {
                    statusBadge(context: context)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    if let snippet = context.state.latestSnippet, !snippet.isEmpty {
                        HStack(spacing: 4) {
                            if let speaker = context.state.latestSpeaker {
                                Text(speaker)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(vinxaTeal)
                            }
                            Text(snippet)
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.7))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .padding(.horizontal, 8)
                    }
                }
            } compactLeading: {
                // ── Compact Leading: Dot + tight fixed-width timer ──────────
                HStack(spacing: 5) {
                    recordingDot(context: context)
                    Text(context.attributes.startDate, style: .timer)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(vinxaTeal)
                        .monospacedDigit()
                        .frame(width: 36, alignment: .leading)
                }
                .padding(.leading, 2)
            } compactTrailing: {
                // ── Compact Trailing: 6-bar audio-responsive waveform ───────
                waveformBars(
                    levels: context.state.waveformLevels,
                    isActive: isActivelyRecording(context),
                    maxHeight: 14
                )
                .padding(.trailing, 2)
            } minimal: {
                // ── Minimal (single pill) ───────────────────────────────────
                waveformBars(
                    levels: Array(context.state.waveformLevels.prefix(4)),
                    isActive: isActivelyRecording(context),
                    maxHeight: 12
                )
            }
        }
    }

    // MARK: - Lock Screen Banner

    @ViewBuilder
    private func lockScreenBanner(context: ActivityViewContext<RecordingActivityAttributes>) -> some View {
        let isActive = isActivelyRecording(context)
        HStack(spacing: 12) {
            // Balanced circular recording badge
            ZStack {
                Circle()
                    .fill((isActive ? Color.red : Color.orange).opacity(0.18))
                    .frame(width: 34, height: 34)
                Circle()
                    .stroke((isActive ? Color.red : Color.orange).opacity(0.4), lineWidth: 1)
                    .frame(width: 34, height: 34)
                Circle()
                    .fill(isActive ? Color.red : Color.orange)
                    .frame(width: 10, height: 10)
                    .shadow(color: isActive ? .red.opacity(0.75) : .orange.opacity(0.6), radius: 4)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("Vinxa Recording")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if context.state.isInterrupted {
                        statusBadge(context: context)
                    }
                }

                Text(
                    (context.state.latestSnippet?.isEmpty == false)
                        ? (context.state.latestSnippet ?? "")
                        : "Listening on-device..."
                )
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Audio-responsive waveform + fixed-width timer (never overflows)
            HStack(spacing: 10) {
                waveformBars(
                    levels: context.state.waveformLevels,
                    isActive: isActive,
                    maxHeight: 22
                )

                Text(context.attributes.startDate, style: .timer)
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundStyle(vinxaTeal)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 54, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    // MARK: - Audio-Responsive Waveform

    @ViewBuilder
    private func waveformBars(levels: [Double], isActive: Bool, maxHeight: CGFloat) -> some View {
        let bars = levels.isEmpty ? [0.2, 0.4, 0.6, 0.5, 0.7, 0.3] : levels
        HStack(spacing: 2) {
            ForEach(Array(bars.enumerated()), id: \.offset) { _, level in
                let clamped = isActive ? min(1.0, max(0.18, level)) : 0.18
                Capsule()
                    .fill(isActive ? vinxaTeal : Color.white.opacity(0.35))
                    .frame(width: 2.2, height: max(3, maxHeight * clamped))
            }
        }
        .frame(height: maxHeight)
        .animation(.easeOut(duration: 0.18), value: levels)
    }

    // MARK: - Shared Components

    private func isActivelyRecording(_ context: ActivityViewContext<RecordingActivityAttributes>) -> Bool {
        context.state.isRecording && !context.state.isInterrupted
    }

    @ViewBuilder
    private func recordingDot(context: ActivityViewContext<RecordingActivityAttributes>) -> some View {
        let isActive = isActivelyRecording(context)
        Circle()
            .fill(isActive ? Color.red : Color.orange)
            .frame(width: 8, height: 8)
            .shadow(color: isActive ? .red.opacity(0.6) : .orange.opacity(0.5), radius: 3)
    }

    @ViewBuilder
    private func statusBadge(context: ActivityViewContext<RecordingActivityAttributes>) -> some View {
        if context.state.isInterrupted {
            Text("Paused")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.orange)
        } else if context.state.isRecording {
            Text("Recording")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(vinxaTeal)
        } else {
            Text("Stopped")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private var vinxaTeal: Color {
        Color(red: 0.098, green: 0.902, blue: 0.82)
    }
}

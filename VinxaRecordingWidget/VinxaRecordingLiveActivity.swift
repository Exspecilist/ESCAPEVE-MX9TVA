// VinxaRecordingLiveActivity.swift
// Lock Screen / Notification banner + Dynamic Island UI — Coastal Scrapbook aesthetic.

import ActivityKit
import SwiftUI
import WidgetKit

struct VinxaRecordingLiveActivity: Widget {
    // Coastal Scrapbook Palette
    private let paperBase = Color(red: 0.949, green: 0.925, blue: 0.882)   // #F2ECE1
    private let paperCard = Color(red: 0.980, green: 0.965, blue: 0.933)   // #FAF6EE
    private let inkPrimary = Color(red: 0.137, green: 0.133, blue: 0.125)  // #232220
    private let inkSecondary = Color(red: 0.341, green: 0.325, blue: 0.306)// #57534E
    private let coralReef = Color(red: 0.886, green: 0.447, blue: 0.357)   // #E2725B
    private let seaGlass = Color(red: 0.533, green: 0.788, blue: 0.725)    // #88C9B9
    private let deepSeaGlass = Color(red: 0.365, green: 0.659, blue: 0.592)// #5DA897

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingActivityAttributes.self) { context in
            // ── Lock Screen / Notification Banner ──────────────────────────
            lockScreenBanner(context: context)
                .activityBackgroundTint(paperBase)
                .activitySystemActionForegroundColor(inkPrimary)
        } dynamicIsland: { context in
            DynamicIsland {
                // ── Expanded Regions ───────────────────────────────────────
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 7) {
                        recordingDot(context: context, size: 10)
                        Text("Vinxa")
                            .font(.system(.subheadline, design: .serif, weight: .bold))
                            .foregroundStyle(paperBase)
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 8) {
                        waveformDots(
                            levels: context.state.waveformLevels,
                            isActive: isActivelyRecording(context),
                            maxHeight: 16
                        )
                        Text(context.attributes.startDate, style: .timer)
                            .font(.system(.callout, design: .monospaced, weight: .semibold))
                            .foregroundStyle(seaGlass)
                            .monospacedDigit()
                            .fixedSize()
                    }
                }

                DynamicIslandExpandedRegion(.center) {
                    statusBadge(context: context, onDarkBackground: true)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    if let snippet = context.state.latestSnippet, !snippet.isEmpty {
                        HStack(spacing: 5) {
                            if let speaker = context.state.latestSpeaker {
                                Text(speaker)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(seaGlass)
                            }
                            Text(snippet)
                                .font(.caption2)
                                .foregroundStyle(paperBase.opacity(0.8))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .padding(.horizontal, 8)
                    }
                }
            } compactLeading: {
                // ── Compact Leading: Coral Dot + Sea-Glass Timer ───────────
                HStack(spacing: 6) {
                    recordingDot(context: context, size: 10)
                    Text(context.attributes.startDate, style: .timer)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(seaGlass)
                        .monospacedDigit()
                        .frame(width: 40, alignment: .leading)
                }
                .padding(.leading, 2)
            } compactTrailing: {
                // ── Compact Trailing: 6-dot Sea-Glass Waveform ─────────────
                waveformDots(
                    levels: context.state.waveformLevels,
                    isActive: isActivelyRecording(context),
                    maxHeight: 14
                )
                .padding(.trailing, 2)
            } minimal: {
                // ── Minimal (single pill) ──────────────────────────────────
                recordingDot(context: context, size: 10)
            }
        }
    }

    // MARK: - Lock Screen / Notification Banner

    @ViewBuilder
    private func lockScreenBanner(context: ActivityViewContext<RecordingActivityAttributes>) -> some View {
        let isActive = isActivelyRecording(context)
        HStack(spacing: 12) {
            // Coral concentric recording circle
            ZStack {
                Circle()
                    .fill((isActive ? coralReef : Color.orange).opacity(0.24))
                    .frame(width: 38, height: 38)
                Circle()
                    .stroke(isActive ? coralReef : Color.orange, lineWidth: 2)
                    .frame(width: 34, height: 34)
                Circle()
                    .fill(isActive ? coralReef : Color.orange)
                    .frame(width: 12, height: 12)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Vinxa Recording")
                        .font(.system(size: 16, weight: .bold, design: .serif))
                        .foregroundStyle(inkPrimary)
                        .lineLimit(1)

                    if context.state.isInterrupted {
                        statusBadge(context: context, onDarkBackground: false)
                    }
                }

                Text(
                    (context.state.latestSnippet?.isEmpty == false)
                        ? (context.state.latestSnippet ?? "")
                        : "Listening on-device..."
                )
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(inkSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Sea-Glass dotted waveform + timer
            HStack(spacing: 10) {
                waveformDots(
                    levels: context.state.waveformLevels,
                    isActive: isActive,
                    maxHeight: 16
                )

                Text(context.attributes.startDate, style: .timer)
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundStyle(deepSeaGlass)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 54, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(paperCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(inkPrimary.opacity(0.85), lineWidth: 1.6)
        )
        .padding(8)
    }

    // MARK: - Audio-Responsive Sea-Glass Dotted Waveform

    @ViewBuilder
    private func waveformDots(levels: [Double], isActive: Bool, maxHeight: CGFloat) -> some View {
        let bars = levels.isEmpty ? [0.25, 0.45, 0.75, 0.6, 0.4, 0.25] : Array(levels.prefix(6))
        HStack(spacing: 3) {
            ForEach(Array(bars.enumerated()), id: \.offset) { _, level in
                let clamped = isActive ? min(1.0, max(0.22, level)) : 0.22
                Capsule()
                    .fill(isActive ? seaGlass : inkSecondary.opacity(0.35))
                    .frame(width: 3.4, height: max(3.4, maxHeight * clamped))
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
    private func recordingDot(context: ActivityViewContext<RecordingActivityAttributes>, size: CGFloat = 9) -> some View {
        let isActive = isActivelyRecording(context)
        Circle()
            .fill(isActive ? coralReef : Color.orange)
            .frame(width: size, height: size)
    }

    @ViewBuilder
    private func statusBadge(context: ActivityViewContext<RecordingActivityAttributes>, onDarkBackground: Bool) -> some View {
        if context.state.isInterrupted {
            Text("Paused")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.orange)
        } else if context.state.isRecording {
            Text("Recording")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(onDarkBackground ? seaGlass : deepSeaGlass)
        } else {
            Text("Stopped")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(onDarkBackground ? paperBase.opacity(0.55) : inkSecondary)
        }
    }
}

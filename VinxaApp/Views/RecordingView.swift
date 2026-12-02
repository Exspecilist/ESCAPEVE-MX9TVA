// RecordingView.swift
// Active recording screen — Coastal Scrapbook aesthetic with live transcript & coral Stop button.

import SwiftUI

struct RecordingView: View {
    @Bindable var service: RecordingService
    var onStop: ([TranscriptLine], TimeInterval) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pulseScale: CGFloat = 1.0
    @State private var enterpriseConsentConfirmed = false

    var body: some View {
        VStack(spacing: 0) {
            // Top Header: "Recording" + Coral Dot + Monospaced Timer
            recordingHeader
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 14)

            // Consent Banner with Lifebuoy Icon
            consentBanner
                .padding(.horizontal, 20)
                .padding(.bottom, 10)

            if AppSettings.shared.captureMode == .enterpriseMeeting {
                enterpriseConsentPill
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }

            // Center Live Transcript Feed
            transcriptSection
                .padding(.horizontal, 20)

            // Bottom Controls: Waveform + Coral Stop Button + "Tap to Stop"
            bottomControls
                .padding(.horizontal, 20)
                .padding(.bottom, 34)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ScrapbookBackground(showsLocalBadge: true)
        }
        .onAppear {
            startPulse()
        }
    }

    // MARK: - Header: Indicator + Timer

    private var recordingHeader: some View {
        HStack(alignment: .center) {
            HStack(spacing: 10) {
                Text("Recording")
                    .font(AppTheme.displayFont(28))
                    .foregroundStyle(AppTheme.inkPrimary)

                // Pulsing Coral-Red Dot
                ZStack {
                    Circle()
                        .fill(AppTheme.coralReef.opacity(0.45))
                        .frame(width: 18, height: 18)
                        .scaleEffect(pulseScale)
                        .opacity(2.0 - Double(pulseScale))
                        .animation(.easeOut(duration: 1.2).repeatForever(autoreverses: false), value: pulseScale)

                    Circle()
                        .fill(AppTheme.coralReef)
                        .frame(width: 14, height: 14)
                        .overlay(
                            Circle()
                                .stroke(AppTheme.inkPrimary, lineWidth: 1.4)
                        )
                }

                if AppSettings.shared.censorMode != .off {
                    Text("Clean Mode")
                        .font(AppTheme.handFont(12))
                        .foregroundStyle(AppTheme.deepOcean)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .inkCapsuleBorder(lineWidth: 1.1, fillColor: AppTheme.seaGlass.opacity(0.35))
                }
            }

            Spacer()

            // Monospaced Timer Capsule
            Text(TimeFormat.mmss(service.elapsed))
                .font(AppTheme.monoFont(16))
                .foregroundStyle(AppTheme.inkPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .inkCapsuleBorder(lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.88))
        }
    }

    // MARK: - Consent Banner

    private var consentBanner: some View {
        ZStack(alignment: .top) {
            TornPaperShape(seed: 9, jagHeight: 2.2, stepWidth: 8.0)
                .fill(AppTheme.paperCard.opacity(0.92))
                .shadow(color: AppTheme.inkPrimary.opacity(0.1), radius: 3, x: 0, y: 2)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(AppTheme.inkPrimary.opacity(0.45), lineWidth: 1)
                        .padding(6)
                )
                .overlay(
                    Text("Make sure everyone in the room knows\nthis conversation is being recorded.")
                        .font(AppTheme.handFont(16))
                        .lineSpacing(2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(AppTheme.inkPrimary)
                        .padding(.horizontal, 18)
                        .padding(.top, 12)
                        .padding(.bottom, 10)
                )
                .frame(minHeight: 74)
                .padding(.top, 14)

            // Lifebuoy / Info badge overlapping top edge
            ZStack {
                Circle()
                    .fill(AppTheme.paperCard)
                    .frame(width: 28, height: 28)
                    .overlay(Circle().stroke(AppTheme.inkPrimary, lineWidth: 1.4))

                Circle()
                    .stroke(AppTheme.coralReef, lineWidth: 3)
                    .frame(width: 22, height: 22)

                Text("i")
                    .font(AppTheme.displayFont(13, bold: true))
                    .foregroundStyle(AppTheme.inkPrimary)
            }
        }
    }

    // MARK: - Transcript Scroll

    private var transcriptSection: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(service.lines) { line in
                        let displayText = ProfanityFilterService.censor(
                            line.text,
                            mode: AppSettings.shared.censorMode
                        ).text
                        ScrapbookTranscriptRow(
                            timestamp: line.timestamp,
                            speaker: line.speaker,
                            text: displayText,
                            isLive: false
                        )
                        .id(line.id)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    if !service.liveText.isEmpty {
                        let displayLive = ProfanityFilterService.censor(
                            service.liveText,
                            mode: AppSettings.shared.censorMode
                        ).text
                        ScrapbookTranscriptRow(
                            timestamp: service.elapsed,
                            speaker: nil,
                            text: displayLive,
                            isLive: true
                        )
                        .id("live-cursor")
                    }
                }
                .padding(.vertical, 12)
            }
            .onChange(of: service.lines.count) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo("live-cursor", anchor: .bottom)
                }
            }
            .onChange(of: service.liveText) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo("live-cursor", anchor: .bottom)
                }
            }
        }
    }

    // MARK: - Bottom Controls: Waveform + Coral Stop Button

    private var bottomControls: some View {
        VStack(spacing: 12) {
            FluidWaveformView(active: service.isRecording, height: 48)
                .opacity(0.65)

            Button {
                let result = service.stop()
                onStop(result.lines, result.duration)
                dismiss()
            } label: {
                VStack(spacing: 8) {
                    ZStack {
                        // Concentric sketchy ripple rings
                        Circle()
                            .stroke(AppTheme.inkPrimary.opacity(0.18), lineWidth: 1)
                            .frame(width: 112, height: 112)

                        Circle()
                            .stroke(AppTheme.inkPrimary.opacity(0.28), lineWidth: 1)
                            .frame(width: 98, height: 98)

                        // Coral watercolor circle
                        Circle()
                            .fill(AppTheme.coralButtonGradient)
                            .frame(width: 84, height: 84)
                            .overlay(
                                Circle()
                                    .stroke(AppTheme.inkPrimary, lineWidth: 2)
                            )
                            .shadow(color: AppTheme.inkPrimary.opacity(0.18), radius: 5, x: 0, y: 3)

                        // Cream rounded-square Stop tile
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(AppTheme.paperCard)
                            .frame(width: 42, height: 42)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(AppTheme.inkPrimary, lineWidth: 1.6)
                            )
                            .overlay(
                                Text("Stop")
                                    .font(AppTheme.handFont(16))
                                    .foregroundStyle(AppTheme.inkPrimary)
                            )
                    }

                    Text("Tap to Stop")
                        .font(AppTheme.handFont(18))
                        .foregroundStyle(AppTheme.inkPrimary)
                }
            }
            .buttonStyle(SquishButtonStyle())
        }
    }

    private var enterpriseConsentPill: some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                enterpriseConsentConfirmed.toggle()
                AppSettings.shared.hasAcceptedRecordingConsent = enterpriseConsentConfirmed
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: enterpriseConsentConfirmed ? "checkmark.shield.fill" : "shield.lefthalf.filled")
                    .font(.system(size: 13, weight: .semibold))
                Text(enterpriseConsentConfirmed ? "Consent Confirmed" : "Tap to Confirm Participant Consent")
                    .font(AppTheme.handFont(14))
            }
            .foregroundStyle(AppTheme.inkPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .inkCapsuleBorder(
                lineWidth: 1.3,
                fillColor: (enterpriseConsentConfirmed ? AppTheme.seaGlass : AppTheme.coralReef).opacity(0.32)
            )
        }
        .buttonStyle(SquishButtonStyle())
    }

    private func startPulse() {
        pulseScale = 2.0
    }
}

// MARK: - Scrapbook Transcript Row

private struct ScrapbookTranscriptRow: View {
    let timestamp: TimeInterval
    let speaker: String?
    let text: String
    let isLive: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(TimeFormat.mmss(timestamp))
                .font(AppTheme.monoFont(12))
                .foregroundStyle(AppTheme.inkSecondary)
                .frame(width: 44, alignment: .leading)
                .padding(.top, 3)

            VStack(alignment: .leading, spacing: 3) {
                if let speaker = speaker {
                    Text(speaker)
                        .font(AppTheme.handFont(13.5))
                        .foregroundStyle(speaker.contains("2") ? AppTheme.coralReef : AppTheme.deepOcean)
                }

                HStack(alignment: .center, spacing: 4) {
                    Text(text)
                        .font(AppTheme.handFont(18))
                        .lineSpacing(3)
                        .foregroundStyle(isLive ? AppTheme.inkSecondary : AppTheme.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    if isLive {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(AppTheme.coralReef)
                            .frame(width: 5, height: 16)
                    }
                }
            }
        }
    }
}

#Preview {
    RecordingView(service: RecordingService(), onStop: { _, _ in })
}

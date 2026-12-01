// RecordingView.swift
// Rebuilt according to the Figma "Vinxa Active Recording Experience" design system.

import SwiftUI

struct RecordingView: View {
    @Bindable var service: RecordingService
    var onStop: ([TranscriptLine], TimeInterval) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pulseScale: CGFloat = 1.0
    @State private var enterpriseConsentConfirmed = false

    var body: some View {
        VStack(spacing: 0) {
            // Top Header: Pulsing Red Dot + "Recording" + Monospace Timer
            recordingHeader
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)

            // Consent Banner
            consentBanner
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

            if AppSettings.shared.captureMode == .enterpriseMeeting {
                enterpriseConsentPill
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }

            // Center Live Transcript Feed
            transcriptSection
                .padding(.horizontal, 18)

            // Bottom Controls: Fluid Waveform + Circular Stop Trigger
            bottomControls
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                VinxaTheme.recordingBackground
                ambientBottomGlow
            }
            .ignoresSafeArea()
        }
        .onAppear {
            startPulse()
        }
    }

    // MARK: - Ambient Glow

    private var ambientBottomGlow: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [
                        VinxaTheme.teal.opacity(0.18),
                        VinxaTheme.violet.opacity(0.18),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: 160
                )
            )
            .frame(width: 280, height: 220)
            .blur(radius: 50)
            .offset(y: 260)
            .clipped()
            .allowsHitTesting(false)
    }

    // MARK: - Header: Indicator + Timer

    private var recordingHeader: some View {
        HStack(alignment: .center) {
            HStack(spacing: 10) {
                // Pulsing Red Dot with Ripple Ping
                ZStack {
                    Circle()
                        .fill(VinxaTheme.recordingRed)
                        .frame(width: 12, height: 12)
                        .scaleEffect(pulseScale)
                        .opacity(2.0 - Double(pulseScale))
                        .animation(.easeOut(duration: 1.2).repeatForever(autoreverses: false), value: pulseScale)

                    Circle()
                        .fill(VinxaTheme.recordingRed)
                        .frame(width: 10, height: 10)
                        .shadow(color: VinxaTheme.recordingRed, radius: 6, x: 0, y: 0)
                }

                Text("Recording")
                    .font(.system(size: 17, weight: .semibold))
                    .tracking(-0.3)
                    .foregroundStyle(VinxaTheme.textPrimary)

                if AppSettings.shared.censorMode != .off {
                    Text("Clean Mode")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(VinxaTheme.teal)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(VinxaTheme.teal.opacity(0.12), in: Capsule())
                        .overlay(Capsule().stroke(VinxaTheme.teal.opacity(0.28), lineWidth: 0.8))
                }
            }

            Spacer()

            // Monospaced Timer Capsule
            HStack(spacing: 6) {
                Text(TimeFormat.mmss(service.elapsed))
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .foregroundStyle(VinxaTheme.textPrimary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.06))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1))
        }
    }

    // MARK: - Consent Banner

    private var consentBanner: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "info.circle")
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.45))

            Text("Make sure everyone in the room knows this conversation is being recorded.")
                .font(.system(size: 12, weight: .regular))
                .lineSpacing(2)
                .foregroundStyle(Color.white.opacity(0.52))

            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.white.opacity(0.065), lineWidth: 1)
        )
    }

    // MARK: - Transcript Scroll

    private var transcriptSection: some View {
        ZStack(alignment: .top) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(service.lines) { line in
                            let displayText = ProfanityFilterService.censor(
                                line.text,
                                mode: AppSettings.shared.censorMode
                            ).text
                            FigmaTranscriptRow(
                                timestamp: line.timestamp,
                                speaker: line.speaker,
                                text: displayText,
                                isLive: false
                            )
                            .id(line.id)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }

                        // Live In-Progress Text
                        if !service.liveText.isEmpty {
                            let displayLive = ProfanityFilterService.censor(
                                service.liveText,
                                mode: AppSettings.shared.censorMode
                            ).text
                            FigmaTranscriptRow(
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

            // Top fade mask
            LinearGradient(
                colors: [VinxaTheme.recordingBackground, VinxaTheme.recordingBackground.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 18)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Bottom Controls: Waveform + Stop Button

    private var bottomControls: some View {
        VStack(spacing: 12) {
            // Fluid Audio Waveform
            FluidWaveformView(active: service.isRecording, height: 68)

            // Circular Unmistakable Red Stop Button (Figma Spec: 68x68 with halo)
            Button {
                let result = service.stop()
                onStop(result.lines, result.duration)
                dismiss()
            } label: {
                ZStack {
                    // Outer halo ring
                    Circle()
                        .strokeBorder(VinxaTheme.recordingRed.opacity(0.35), lineWidth: 1.5)
                        .frame(width: 80, height: 80)
                        .shadow(color: VinxaTheme.recordingRed.opacity(0.3), radius: 14, x: 0, y: 0)

                    // Inner red button
                    Circle()
                        .fill(VinxaTheme.recordingRed)
                        .frame(width: 68, height: 68)
                        .shadow(color: VinxaTheme.recordingRed.opacity(0.55), radius: 14, x: 0, y: 6)
                        .overlay(
                            Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                        )

                    // White rounded square stop symbol (22x22)
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 22, height: 22)
                        .shadow(color: Color.black.opacity(0.2), radius: 2, x: 0, y: 1)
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
                    .font(.system(size: 12, weight: .semibold))
                Text(enterpriseConsentConfirmed ? "Consent Confirmed" : "Tap to Confirm Participant Consent")
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(enterpriseConsentConfirmed ? VinxaTheme.teal : Color.orange)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .background(
                (enterpriseConsentConfirmed ? VinxaTheme.teal : Color.orange).opacity(0.12)
            )
            .clipShape(Capsule())
            .overlay(
                Capsule().stroke(
                    (enterpriseConsentConfirmed ? VinxaTheme.teal : Color.orange).opacity(0.35),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(SquishButtonStyle())
    }

    private func startPulse() {
        pulseScale = 2.2
    }
}

// MARK: - Figma Transcript Row Component

private struct FigmaTranscriptRow: View {
    let timestamp: TimeInterval
    let speaker: String?
    let text: String
    let isLive: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // Small Monospaced Gray Timestamp
            Text(TimeFormat.mmss(timestamp))
                .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.38))
                .frame(width: 38, alignment: .leading)
                .padding(.top, 2)

            // Content
            VStack(alignment: .leading, spacing: 3) {
                if let speaker = speaker {
                    Text(speaker)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(
                            speaker.contains("2") ? VinxaTheme.lightViolet : VinxaTheme.teal
                        )
                }

                HStack(alignment: .center, spacing: 4) {
                    Text(text)
                        .font(.system(size: 16, weight: .medium))
                        .lineSpacing(3)
                        .foregroundStyle(isLive ? Color.white.opacity(0.48) : VinxaTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    // Pulsing teal cursor on active line
                    if isLive {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(VinxaTheme.teal)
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

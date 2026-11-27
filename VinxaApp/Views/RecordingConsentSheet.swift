// RecordingConsentSheet.swift
// Pre-recording participant consent & privacy confirmation modal.

import SwiftUI

struct RecordingConsentSheet: View {
    @Environment(\.dismiss) private var dismiss

    var onAgreeAndStart: () -> Void

    @State private var hasInformedParticipants = false
    @State private var dontAskAgain = false

    var body: some View {
        ZStack {
            VinxaTheme.background.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                // Header
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(VinxaTheme.teal.opacity(0.14))
                            .frame(width: 40, height: 40)
                        Image(systemName: "mic.badge.plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(VinxaTheme.teal)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Before You Record")
                            .font(.title3.bold())
                            .foregroundStyle(VinxaTheme.textPrimary)
                        Text("Participant consent & privacy notice")
                            .font(.caption)
                            .foregroundStyle(VinxaTheme.textSecondary)
                    }

                    Spacer()
                }

                // Body Card
                VStack(alignment: .leading, spacing: 10) {
                    Text("Recording laws vary by region. Please make sure everyone in this meeting or conversation knows they are being recorded and transcribed.")
                        .font(.subheadline)
                        .lineSpacing(3)
                        .foregroundStyle(VinxaTheme.textPrimary.opacity(0.9))

                    Text("Audio is processed privately according to your selected AI engine in Settings.")
                        .font(.caption)
                        .lineSpacing(2)
                        .foregroundStyle(VinxaTheme.textSecondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(VinxaTheme.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(VinxaTheme.cardBorder, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                // Required Consent Checkbox
                checkboxRow(
                    isChecked: $hasInformedParticipants,
                    title: "I have informed all participants and have their consent to record.",
                    isMuted: false
                )

                // Optional Don't Ask Again Checkbox
                checkboxRow(
                    isChecked: $dontAskAgain,
                    title: "Don't ask me again",
                    isMuted: true
                )

                Spacer(minLength: 4)

                // Actions
                VStack(spacing: 10) {
                    Button {
                        let settings = AppSettings.shared
                        settings.hasAcceptedRecordingConsent = true
                        if dontAskAgain {
                            settings.alwaysAskBeforeRecording = false
                        }
                        dismiss()
                        onAgreeAndStart()
                    } label: {
                        Text("Agree & Start Recording")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(hasInformedParticipants ? Color.black : VinxaTheme.textMuted)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(
                                hasInformedParticipants
                                    ? AnyShapeStyle(VinxaTheme.brandGradient)
                                    : AnyShapeStyle(Color.white.opacity(0.08))
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(SquishButtonStyle())
                    .disabled(!hasInformedParticipants)

                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(VinxaTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(VinxaTheme.cardBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(VinxaTheme.cardBorder, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(SquishButtonStyle())
                }
            }
            .padding(22)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func checkboxRow(isChecked: Binding<Bool>, title: String, isMuted: Bool) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                isChecked.wrappedValue.toggle()
            }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isChecked.wrappedValue ? "checkmark.square.fill" : "square")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isChecked.wrappedValue ? VinxaTheme.teal : VinxaTheme.textMuted)

                Text(title)
                    .font(isMuted ? .caption : .subheadline.weight(.medium))
                    .foregroundStyle(isMuted ? VinxaTheme.textSecondary : VinxaTheme.textPrimary)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    RecordingConsentSheet(onAgreeAndStart: {})
}

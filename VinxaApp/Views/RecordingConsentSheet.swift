// RecordingConsentSheet.swift
// Pre-recording participant consent & privacy confirmation modal — Coastal Scrapbook style.

import SwiftUI

struct RecordingConsentSheet: View {
    @Environment(\.dismiss) private var dismiss

    var onAgreeAndStart: () -> Void

    @State private var hasInformedParticipants = false
    @State private var dontAskAgain = false

    var body: some View {
        ZStack {
            ScrapbookBackground(showsLocalBadge: true)

            VStack(alignment: .leading, spacing: 18) {
                // Header
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(AppTheme.seaGlass.opacity(0.65))
                            .frame(width: 44, height: 44)
                            .overlay(Circle().stroke(AppTheme.inkPrimary, lineWidth: 1.5))
                        Image(systemName: "mic.badge.plus")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(AppTheme.inkPrimary)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Before You Record")
                            .font(AppTheme.displayFont(22, bold: true))
                            .foregroundStyle(AppTheme.inkPrimary)
                        Text("Participant consent & privacy notice")
                            .font(AppTheme.handFont(14.5))
                            .foregroundStyle(AppTheme.inkSecondary)
                    }

                    Spacer()
                }

                // Body Card
                VStack(alignment: .leading, spacing: 6) {
                    Text("Per Indian privacy & DPDP norms, inform participants before recording.")
                        .font(AppTheme.handFont(16))
                        .lineSpacing(2)
                        .foregroundStyle(AppTheme.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Audio is processed privately per your Settings.")
                        .font(AppTheme.handFont(14))
                        .foregroundStyle(AppTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .inkBorder(cornerRadius: 14, lineWidth: 1.5, fillColor: AppTheme.paperWarm.opacity(0.6))

                // Required Consent Checkbox
                checkboxRow(
                    isChecked: $hasInformedParticipants,
                    title: "I have informed all & have their consent.",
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
                VStack(spacing: 12) {
                    Button {
                        let settings = AppSettings.shared
                        settings.hasAcceptedRecordingConsent = true
                        if dontAskAgain {
                            settings.alwaysAskBeforeRecording = false
                        }
                        dismiss()
                        onAgreeAndStart()
                    } label: {
                        ZStack {
                            TornPaperShape(seed: 41, jagHeight: 2.6, stepWidth: 7.5)
                                .fill(Color(hex: "FBF8F1"))
                                .shadow(color: AppTheme.inkPrimary.opacity(0.16), radius: 3, x: 0, y: 2)

                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(
                                    hasInformedParticipants
                                        ? AnyShapeStyle(AppTheme.recordCardGradient)
                                        : AnyShapeStyle(AppTheme.paperWarm.opacity(0.7))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(AppTheme.inkPrimary.opacity(hasInformedParticipants ? 0.9 : 0.4), lineWidth: 1.5)
                                )
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)

                            Text("Agree & Start Recording")
                                .font(AppTheme.handFont(19))
                                .foregroundStyle(hasInformedParticipants ? AppTheme.inkPrimary : AppTheme.inkMuted)
                        }
                        .frame(height: 54)
                    }
                    .buttonStyle(SquishButtonStyle())
                    .disabled(!hasInformedParticipants)

                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel")
                            .font(AppTheme.handFont(18))
                            .foregroundStyle(AppTheme.inkPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .inkBorder(cornerRadius: 12, lineWidth: 1.5, fillColor: AppTheme.paperCard.opacity(0.9))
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
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isChecked.wrappedValue ? AppTheme.seaGlass.opacity(0.7) : AppTheme.paperCard)
                        .frame(width: 22, height: 22)
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(isMuted && !isChecked.wrappedValue ? AppTheme.inkMuted : AppTheme.inkPrimary, lineWidth: 1.5)
                        )

                    if isChecked.wrappedValue {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AppTheme.inkPrimary)
                    }
                }
                .padding(.top, 1)

                Text(title)
                    .font(AppTheme.handFont(isMuted ? 15 : 17))
                    .foregroundStyle(isMuted ? AppTheme.inkSecondary : AppTheme.inkPrimary)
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

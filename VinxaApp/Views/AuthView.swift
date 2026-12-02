// AuthView.swift
// First-launch onboarding & sign-in screen (Apple, Google, or Guest) — Coastal Scrapbook style.

import AuthenticationServices
import SwiftUI

struct AuthView: View {
    @Bindable var authManager: AuthManager
    var onDismiss: (() -> Void)? = nil

    var body: some View {
        ZStack {
            ScrapbookBackground(showsLocalBadge: true)

            VStack(spacing: 0) {
                Spacer(minLength: 16)

                // Coastal Emblem + Welcome Title
                VStack(spacing: 14) {
                    Image("emblem_vinxa_coastal")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 320, maxHeight: 200)
                        .blendMode(.multiply)

                    VStack(spacing: 10) {
                        ZStack {
                            Text("WELCOME TO VINXA")
                                .font(AppTheme.displayFont(31))
                                .tracking(0.5)
                                .foregroundStyle(AppTheme.coralReef.opacity(0.65))
                                .offset(x: 1.5, y: 2)

                            Text("WELCOME TO VINXA")
                                .font(AppTheme.displayFont(31))
                                .tracking(0.5)
                                .foregroundStyle(AppTheme.inkPrimary)
                        }
                        .multilineTextAlignment(.center)

                        Text("Private, on-device meeting\nnotes and live transcription.")
                            .font(AppTheme.monoFont(15))
                            .lineSpacing(4)
                            .foregroundStyle(AppTheme.inkPrimary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                    }
                }

                Spacer(minLength: 24)

                // Torn-Paper Auth Buttons
                VStack(spacing: 12) {
                    // 1. Continue with Apple (torn-paper visual + native SignInWithAppleButton hit target)
                    ZStack {
                        TornPaperButtonVisual(
                            stripColor: AppTheme.steelSky,
                            seed: 5,
                            height: 56
                        ) {
                            HStack(spacing: 10) {
                                Image(systemName: "apple.logo")
                                    .font(.system(size: 18, weight: .semibold))
                                Text("Continue with Apple")
                                    .font(AppTheme.handFont(20))
                                Spacer()
                                Image(systemName: "water.waves")
                                    .font(.system(size: 15))
                                    .foregroundStyle(AppTheme.inkPrimary.opacity(0.6))
                            }
                            .padding(.horizontal, 18)
                        }

                        SignInWithAppleButton(.continue) { request in
                            authManager.configureAppleRequest(request)
                        } onCompletion: { result in
                            authManager.handleAppleSignIn(result)
                            if AppSettings.shared.authMode == .apple {
                                onDismiss?()
                            }
                        }
                        .frame(height: 54)
                        .opacity(0.015)
                    }
                    .frame(height: 56)

                    // 2. Continue with Google
                    Button {
                        Task {
                            await authManager.signInWithGoogle()
                            if AppSettings.shared.authMode == .google {
                                onDismiss?()
                            }
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "water.waves")
                                .font(.system(size: 15))
                                .foregroundStyle(AppTheme.inkPrimary.opacity(0.6))

                            if authManager.isSigningIn {
                                ProgressView()
                                    .tint(AppTheme.inkPrimary)
                            } else {
                                Text("G")
                                    .font(AppTheme.displayFont(18))
                                    .foregroundStyle(AppTheme.inkPrimary)
                            }

                            Text("Continue with Google")
                                .font(AppTheme.handFont(20))
                        }
                        .padding(.horizontal, 18)
                    }
                    .buttonStyle(TornPaperButtonStyle(stripColor: AppTheme.coralReef, seed: 13, height: 56))
                    .disabled(authManager.isSigningIn)

                    // 3. Continue as Guest
                    Button {
                        authManager.continueAsGuest()
                        onDismiss?()
                    } label: {
                        HStack(spacing: 10) {
                            Spacer()
                            Text("Continue as Guest")
                                .font(AppTheme.handFont(20))
                            Spacer()
                            Image(systemName: "sun.max")
                                .font(.system(size: 17))
                                .foregroundStyle(AppTheme.inkPrimary.opacity(0.75))
                        }
                        .padding(.horizontal, 18)
                    }
                    .buttonStyle(TornPaperButtonStyle(stripColor: AppTheme.seaGlass, seed: 21, height: 56))

                    Text("Guest recordings stay 100% local on your iPhone.\nYou can sign in later in Settings.")
                        .font(AppTheme.handFont(14.5))
                        .foregroundStyle(AppTheme.inkSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 6)
                        .padding(.horizontal, 12)
                }
                .padding(.horizontal, 26)
                .padding(.bottom, 58)
            }
        }
        .alert("Sign-In Error", isPresented: .constant(authManager.authError != nil)) {
            Button("OK") { authManager.authError = nil }
        } message: {
            Text(authManager.authError ?? "")
        }
    }
}

private struct TornPaperButtonVisual<Content: View>: View {
    var stripColor: Color
    var seed: Int
    var height: CGFloat
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            TornPaperShape(seed: seed, jagHeight: 2.8, stepWidth: 7.5)
                .fill(Color(hex: "FBF8F1"))
                .shadow(color: AppTheme.inkPrimary.opacity(0.18), radius: 3, x: 0, y: 2)

            content()
                .foregroundStyle(AppTheme.inkPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: height - 10)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(stripColor)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(AppTheme.inkPrimary.opacity(0.85), lineWidth: 1.5)
                )
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
        }
        .frame(height: height)
    }
}

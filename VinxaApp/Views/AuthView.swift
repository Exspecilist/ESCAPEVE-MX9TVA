// AuthView.swift
// First-launch onboarding & sign-in screen (Apple, Google, or Guest).

import AuthenticationServices
import SwiftUI

struct AuthView: View {
    @Bindable var authManager: AuthManager
    var onDismiss: (() -> Void)? = nil

    var body: some View {
        ZStack {
            VinxaTheme.background.ignoresSafeArea()
            ambientGlow

            VStack(spacing: 0) {
                Spacer()

                // Brand Hero
                VStack(spacing: 16) {
                    VinxaLogoView(size: 88, glow: .intense)

                    VStack(spacing: 8) {
                        Text("Welcome to Vinxa")
                            .font(.system(size: 30, weight: .bold))
                            .tracking(-0.6)
                            .foregroundStyle(VinxaTheme.textPrimary)

                        Text("Private, on-device meeting notes and live transcription.")
                            .font(.subheadline)
                            .foregroundStyle(VinxaTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                    }
                }

                Spacer()

                // Auth Card
                VStack(spacing: 12) {
                    // 1. Continue with Apple
                    SignInWithAppleButton(.continue) { request in
                        authManager.configureAppleRequest(request)
                    } onCompletion: { result in
                        authManager.handleAppleSignIn(result)
                        if AppSettings.shared.authMode == .apple {
                            onDismiss?()
                        }
                    }
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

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
                            if authManager.isSigningIn {
                                ProgressView()
                                    .tint(VinxaTheme.textPrimary)
                            } else {
                                Text("G")
                                    .font(.system(size: 16, weight: .bold, design: .rounded))
                                    .foregroundStyle(VinxaTheme.brandGradient)
                                    .frame(width: 24, height: 24)
                                    .background(Color.white.opacity(0.08))
                                    .clipShape(Circle())
                            }

                            Text("Continue with Google")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(VinxaTheme.textPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(VinxaTheme.cardBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(VinxaTheme.cardBorderHover, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(SquishButtonStyle())
                    .disabled(authManager.isSigningIn)

                    // 3. Continue as Guest
                    Button {
                        authManager.continueAsGuest()
                        onDismiss?()
                    } label: {
                        Text("Continue as Guest")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(VinxaTheme.textTeal)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(VinxaTheme.teal.opacity(0.08))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(VinxaTheme.teal.opacity(0.22), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(SquishButtonStyle())
                    .padding(.top, 2)

                    Text("Guest recordings stay 100% local on your iPhone. You can sign in later in Settings.")
                        .font(.caption)
                        .foregroundStyle(VinxaTheme.textMuted)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                        .padding(.horizontal, 8)
                }
                .padding(20)
                .background(VinxaTheme.cardBackground.opacity(0.85))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(VinxaTheme.cardBorder, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
        }
        .alert("Sign-In Error", isPresented: .constant(authManager.authError != nil)) {
            Button("OK") { authManager.authError = nil }
        } message: {
            Text(authManager.authError ?? "")
        }
    }

    private var ambientGlow: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [VinxaTheme.teal.opacity(0.2), Color.clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 180
                    )
                )
                .frame(width: 320, height: 320)
                .blur(radius: 65)
                .offset(x: -70, y: -220)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [VinxaTheme.violet.opacity(0.22), Color.clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 180
                    )
                )
                .frame(width: 320, height: 320)
                .blur(radius: 65)
                .offset(x: 80, y: 240)
        }
        .allowsHitTesting(false)
    }
}

#Preview {
    AuthView(authManager: AuthManager())
}

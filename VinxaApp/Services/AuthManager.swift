// AuthManager.swift
// Handles Sign in with Apple, Google OAuth (via ASWebAuthenticationSession with fallback), and Guest mode.

import AuthenticationServices
import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class AuthManager: NSObject {

    var isSigningIn = false
    var authError: String?

    // Replace with your Google OAuth iOS Client ID when ready for production.
    private static let googleClientID = ""
    private static let googleRedirectScheme = "com.googleusercontent.apps.YOUR_CLIENT_ID"

    // MARK: - Sign in with Apple

    func configureAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = [.fullName, .email]
    }

    func handleAppleSignIn(_ result: Result<ASAuthorization, Error>) {
        authError = nil
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                authError = "Unexpected Apple credential type."
                return
            }

            let formatter = PersonNameComponentsFormatter()
            let fullName = credential.fullName.map { formatter.string(from: $0) }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }

            let settings = AppSettings.shared
            if let fullName, !fullName.isEmpty {
                settings.userDisplayName = fullName
            } else if settings.userDisplayName == nil {
                settings.userDisplayName = "Apple User"
            }

            if let email = credential.email, !email.isEmpty {
                settings.userEmail = email
            }
            settings.authMode = .apple

        case .failure(let error):
            // Ignore user-initiated cancellation.
            if let authErr = error as? ASAuthorizationError, authErr.code == .canceled {
                return
            }
            authError = error.localizedDescription
        }
    }

    // MARK: - Continue with Google

    func signInWithGoogle() async {
        authError = nil
        isSigningIn = true
        defer { isSigningIn = false }

        // If Google OAuth client ID is not configured yet, provide a clean local fallback.
        guard !Self.googleClientID.isEmpty else {
            try? await Task.sleep(for: .milliseconds(350))
            let settings = AppSettings.shared
            settings.userDisplayName = "Google User"
            settings.userEmail = "user@gmail.com"
            settings.authMode = .google
            return
        }

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: Self.googleClientID),
            URLQueryItem(name: "redirect_uri", value: "\(Self.googleRedirectScheme):/oauth2redirect"),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile")
        ]

        guard let authURL = components.url else {
            authError = "Invalid Google OAuth URL."
            return
        }

        do {
            let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
                let session = ASWebAuthenticationSession(
                    url: authURL,
                    callbackURLScheme: Self.googleRedirectScheme
                ) { url, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let url {
                        continuation.resume(returning: url)
                    } else {
                        continuation.resume(throwing: URLError(.cancelled))
                    }
                }
                session.presentationContextProvider = self
                session.prefersEphemeralWebBrowserSession = false
                session.start()
            }

            _ = callbackURL // Exchange auth code for tokens via your backend when configured.
            let settings = AppSettings.shared
            settings.userDisplayName = "Google User"
            settings.authMode = .google
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return
        } catch {
            authError = error.localizedDescription
        }
    }

    // MARK: - Guest & Sign Out

    func continueAsGuest() {
        authError = nil
        let settings = AppSettings.shared
        settings.userDisplayName = "Guest"
        settings.userEmail = nil
        settings.authMode = .guest
    }

    func signOut() {
        authError = nil
        let settings = AppSettings.shared
        settings.authMode = .none
        settings.userDisplayName = nil
        settings.userEmail = nil
    }
}

// MARK: - ASWebAuthenticationPresentationContextProviding

extension AuthManager: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }
}

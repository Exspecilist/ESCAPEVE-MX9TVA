// VinxaAppApp.swift
// App entry point. Attaches the SwiftData model container for Session.

import SwiftUI
import SwiftData

@main
struct VinxaAppApp: App {
    @State private var settings = AppSettings.shared
    @State private var authManager = AuthManager()

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([Session.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            Group {
                if settings.authMode == .none {
                    AuthView(authManager: authManager)
                } else {
                    MainTabView()
                }
            }
            .animation(.easeInOut(duration: 0.25), value: settings.authMode)
        }
        .modelContainer(sharedModelContainer)
    }
}

// VinxaAppApp.swift
// App entry point. Attaches the SwiftData model container for Session.

import SwiftUI
import SwiftData

@main
struct VinxaAppApp: App {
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
            HomeView()
        }
        .modelContainer(sharedModelContainer)
    }
}

import SwiftUI
import SwiftData
import SimpleScribeCore

/// App entry point. Builds the SwiftData container from the single schema definition in
/// `SimpleScribeCore` and injects it into the environment. The visible surface is a
/// placeholder root for Phase 1 — real library UI arrives in Phase 3.
@main
struct SimpleScribeApp: App {
    private let container: ModelContainer

    init() {
        do {
            container = try LibrarySchema.makeContainer()
        } catch {
            // A library that cannot open its store is unusable; fail loudly in Phase 1.
            fatalError("Failed to create the SwiftData container: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}

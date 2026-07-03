import SwiftUI
import SwiftData
import SimpleScribeCore

/// App entry point. Builds the SwiftData container from the single schema definition in
/// `SimpleScribeCore` and injects it into the environment. The visible surface is a
/// placeholder root for Phase 1/2 — real library UI arrives in Phase 3.
@main
struct SimpleScribeApp: App {
    private let container: ModelContainer
    private let importCoordinator: ImportCoordinator

    init() {
        do {
            container = try LibrarySchema.makeContainer()
        } catch {
            // A library that cannot open its store is unusable; fail loudly in Phase 1.
            fatalError("Failed to create the SwiftData container: \(error)")
        }
        importCoordinator = ImportCoordinator(modelContainer: container)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(importCoordinator)
                // Phase 2: the "Copy to SimpleScribe" share-sheet path. The system has
                // already copied the file into our container (no security-scoped access
                // needed) and hands us its local URL here; this is the same
                // `importFiles(_:)` the in-app file picker calls.
                .onOpenURL { url in
                    Task { await importCoordinator.importFiles([url]) }
                }
        }
        .modelContainer(container)
    }
}

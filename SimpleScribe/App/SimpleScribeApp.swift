import SwiftUI
import SwiftData
import SimpleScribeCore

/// App entry point. Builds the SwiftData container from the single schema definition in
/// `SimpleScribeCore` and hands `LibraryStore` + `ImportCoordinator` + `PlaybackService`
/// down to the real library UI (`RootView` -> `LibraryView`, Phase 3). `PlaybackService` is
/// constructed exactly once here, for the same reason `libraryStore`/`importCoordinator`
/// are: it is the app's single owner of the `AVAudioSession` (Phase 5), not a per-screen
/// object.
@main
struct SimpleScribeApp: App {
    private let container: ModelContainer
    private let libraryStore: LibraryStore
    private let importCoordinator: ImportCoordinator
    private let playbackService: PlaybackService

    init() {
        do {
            container = try LibrarySchema.makeContainer()
        } catch {
            // A library that cannot open its store is unusable; fail loudly in Phase 1.
            fatalError("Failed to create the SwiftData container: \(error)")
        }
        libraryStore = LibraryStore(container: container)
        importCoordinator = ImportCoordinator(modelContainer: container)
        playbackService = PlaybackService(store: libraryStore)
    }

    var body: some Scene {
        WindowGroup {
            RootView(store: libraryStore, importCoordinator: importCoordinator, playback: playbackService)
        }
        .modelContainer(container)
    }
}

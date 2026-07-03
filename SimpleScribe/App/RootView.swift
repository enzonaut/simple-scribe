import SimpleScribeCore
import SwiftUI

/// The app's root: owns the single `LibraryViewModel` for the app's lifetime (created
/// once in `init`, held in `@State` so it survives view re-renders) and hosts the real
/// library UI (`LibraryView`, Phase 3). Also wires the "Copy to SimpleScribe" share-sheet
/// path through the *same* `viewModel.importFiles(_:)` the in-app picker uses, so a
/// share-sheet import refreshes the grid exactly like an in-app one.
struct RootView: View {
    @State private var viewModel: LibraryViewModel

    init(store: LibraryStore, importCoordinator: ImportCoordinator, playback: PlaybackService) {
        _viewModel = State(initialValue: LibraryViewModel(store: store, importCoordinator: importCoordinator, playback: playback))
    }

    var body: some View {
        LibraryView(viewModel: viewModel)
            // The system has already copied the file into our container (no
            // security-scoped access needed) and hands us its local URL here; this is
            // the same `importFiles(_:)` the in-app file picker calls.
            .onOpenURL { url in
                Task { await viewModel.importFiles([url]) }
            }
    }
}

#Preview {
    let container = try! LibrarySchema.makeInMemoryContainer()
    let store = LibraryStore(container: container)
    RootView(
        store: store,
        importCoordinator: ImportCoordinator(modelContainer: container),
        playback: PlaybackService(store: store)
    )
}

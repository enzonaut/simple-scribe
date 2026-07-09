import SimpleScribeCore
import SwiftUI

/// The app's root: owns the single `LibraryViewModel` for the app's lifetime (created
/// once in `init`, held in `@State` so it survives view re-renders) and hosts the real
/// library UI as two tabs (PB-3: Books, Audio -- both `LibraryView` instances sharing this
/// one view model, see its own doc comment). Also wires the "Copy to SimpleScribe"
/// share-sheet path through the *same* `viewModel.importFiles(_:)` the in-app picker uses
/// (tab-independent -- it lands the imported book by format regardless of which tab is
/// active), so a share-sheet import refreshes both tabs exactly like an in-app one.
///
/// Owns the `.fullScreenCover` reader presentation, attached once above the `TabView` --
/// see `LibraryView`'s doc comment for why it must live here and not inside each tab.
struct RootView: View {
    @State private var viewModel: LibraryViewModel
    @State private var selectedTab: LibraryTab = .books

    init(store: LibraryStore, importCoordinator: ImportCoordinator, playback: PlaybackService) {
        _viewModel = State(initialValue: LibraryViewModel(store: store, importCoordinator: importCoordinator, playback: playback))
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(LibraryTab.allCases) { tab in
                LibraryView(viewModel: viewModel, tab: tab)
                    .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                    .tag(tab)
            }
        }
        // Attached here, above the `TabView`, not inside each tab's own `LibraryView`:
        // `.fullScreenCover` presents modally over the *entire window* no matter where in
        // the view hierarchy it's attached, so one modifier here covers both tabs in every
        // column-visibility state -- iPad in both orientations, iPhone landscape included
        // (FS-1, PB-5). `item:` hands the unwrapped `Book` straight to the closure instead
        // of a forced-unwrap; `viewModel.openedBook` (nil = library showing) is the router
        // `BookCell.openBook(_:)` sets and the reader's own Done button clears.
        .fullScreenCover(item: openedBookBinding) { book in
            NavigationStack {
                BookDestination.view(for: book, store: viewModel.store, playback: viewModel.playback)
                    .toolbar {
                        // Every reader/player screen assumes a NavigationStack ancestor for
                        // its own toolbar (EPUB font controls, etc.) -- this modifier merges
                        // with each screen's own `.toolbar` rather than replacing it.
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { viewModel.closeBook() }
                                .accessibilityIdentifier("CloseReaderButton")
                        }
                    }
            }
        }
        // The system has already copied the file into our container (no
        // security-scoped access needed) and hands us its local URL here; this is
        // the same `importFiles(_:)` the in-app file picker calls.
        .onOpenURL { url in
            Task { await viewModel.importFiles([url]) }
        }
    }

    private var openedBookBinding: Binding<Book?> {
        Binding(
            get: { viewModel.openedBook },
            set: { newValue in
                if let newValue { viewModel.openBook(newValue) } else { viewModel.closeBook() }
            }
        )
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

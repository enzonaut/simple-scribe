import SimpleScribeCore
import SwiftUI

/// The library's root: a `NavigationSplitView` that gives iPad a persistent two-column
/// canvas (sidebar + grid always visible in regular width) while iPhone opens straight
/// into the grid -- the primary task -- with the sidebar one tap away
/// (`preferredCompactColumn`). This is the "compact equivalent," not a scaled-down
/// two-pane layout (DW-3.1, plan constraint: iPad exploits the canvas).
struct LibraryView: View {
    let viewModel: LibraryViewModel

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var preferredCompactColumn: NavigationSplitViewColumn = .detail

    // Read at the *window* level, not inside a column: a NavigationSplitView column
    // gets its own contextual horizontalSizeClass based on its own rendered width (the
    // narrow sidebar column reads `.compact` even on a regular-width iPad showing both
    // columns at once). The sidebar's "return to grid" button should only appear when
    // the *device* is actually compact (iPhone, one column visible at a time) -- so it's
    // computed once here and passed down explicitly instead of re-read per column.
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        NavigationSplitView(
            columnVisibility: $columnVisibility,
            preferredCompactColumn: $preferredCompactColumn
        ) {
            CollectionSidebarView(
                viewModel: viewModel,
                preferredCompactColumn: $preferredCompactColumn,
                isCompactDevice: horizontalSizeClass == .compact
            )
        } detail: {
            NavigationStack {
                BookGridView(viewModel: viewModel)
            }
        }
        .navigationSplitViewStyle(.balanced)
        // Attached here, above the split view, not inside `BookGridView`: `.fullScreenCover`
        // always presents modally over the *entire window* no matter where in the view
        // hierarchy it's attached, so this single modifier covers the sidebar/grid split
        // in every column-visibility state -- iPad in both orientations, iPhone landscape
        // included (FS-1). `item:` hands the unwrapped `Book` straight to the closure
        // instead of a forced-unwrap; `viewModel.openedBook` (nil = library showing) is the
        // router `BookCell.openBook(_:)` sets and the reader's own Done button clears.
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
    LibraryView(viewModel: LibraryViewModel(
        store: store,
        importCoordinator: ImportCoordinator(modelContainer: container),
        playback: PlaybackService(store: store)
    ))
}

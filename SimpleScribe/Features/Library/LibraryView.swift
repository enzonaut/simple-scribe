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

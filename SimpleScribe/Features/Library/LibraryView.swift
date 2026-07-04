import SimpleScribeCore
import SwiftUI

/// One tab's library surface (PB-3: Books or Audio): a `NavigationSplitView` that gives
/// iPad a persistent two-column canvas (sidebar + grid always visible in regular width)
/// while iPhone opens straight into the grid -- the primary task -- with the sidebar one
/// tap away (`preferredCompactColumn`). This is the "compact equivalent," not a scaled-down
/// two-pane layout (DW-3.1, plan constraint: iPad exploits the canvas).
///
/// Both tabs share the *same* `viewModel` (one shared data owner, see that type's own doc
/// comment) but each reads/writes its own `LibraryFilterState` -- `filterStateBinding`
/// below is the one place that picks which of `viewModel.booksFilterState`/
/// `audioFilterState` this tab's sidebar and grid are bound to.
///
/// Does **not** own the `.fullScreenCover` reader presentation -- `RootView` does, exactly
/// once, wrapping the whole `TabView` (not one per tab). `viewModel.openedBook` is shared
/// across both tabs' `LibraryView` instances; a `.fullScreenCover` attached separately in
/// each tab's own view tree would both be bound to that same shared state and race to
/// present it. `.fullScreenCover` presents over the entire window regardless of where in
/// the hierarchy it's attached, so attaching it once at `RootView` still covers both tabs
/// in every column-visibility state and orientation (FS-1's original reasoning, now scoped
/// one level up).
struct LibraryView: View {
    let viewModel: LibraryViewModel
    let tab: LibraryTab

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
                tab: tab,
                filterState: filterStateBinding,
                preferredCompactColumn: $preferredCompactColumn,
                isCompactDevice: horizontalSizeClass == .compact
            )
        } detail: {
            NavigationStack {
                BookGridView(viewModel: viewModel, tab: tab, filterState: filterStateBinding)
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    private var filterStateBinding: Binding<LibraryFilterState> {
        switch tab {
        case .books:
            return Binding(get: { viewModel.booksFilterState }, set: { viewModel.booksFilterState = $0 })
        case .audio:
            return Binding(get: { viewModel.audioFilterState }, set: { viewModel.audioFilterState = $0 })
        }
    }
}

#Preview {
    let container = try! LibrarySchema.makeInMemoryContainer()
    let store = LibraryStore(container: container)
    LibraryView(
        viewModel: LibraryViewModel(
            store: store,
            importCoordinator: ImportCoordinator(modelContainer: container),
            playback: PlaybackService(store: store)
        ),
        tab: .books
    )
}

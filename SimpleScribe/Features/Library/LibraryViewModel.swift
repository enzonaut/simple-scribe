import Foundation
import Observation
import SimpleScribeCore

/// The library screen's single state owner: wraps `LibraryStore` (query + collection
/// CRUD) and `ImportCoordinator` (Phase 2's import surface) behind one `@Observable`
/// façade, and is the "view-model-level fetch + in-memory filter" the plan's own
/// uncertainty note names as the fallback for dynamic compound `@Query` predicates.
///
/// There is no live SwiftData observation wired up here -- every mutating action calls
/// `refresh()` explicitly afterward (the same shape `ImportCoordinator` already
/// established). At personal-library scale a full re-fetch is negligible, and it keeps
/// every state transition explicit and easy to reason about.
@MainActor
@Observable
final class LibraryViewModel {
    /// Exposed (not `private`) so `BookGridView` can hand it to `BookDestination.view(for:
    /// store:playback:)` -- reader screens (Phase 4) persist position through the same
    /// store/context every other book mutation in this app already goes through.
    let store: LibraryStore
    /// Exposed for the same reason as `store`: the audio player screen (Phase 5) needs the
    /// app's single shared `PlaybackService`, not a copy.
    let playback: PlaybackService
    private let importCoordinator: ImportCoordinator

    private(set) var allBooks: [Book] = []
    private(set) var collections: [BookCollection] = []

    /// Two tabs (PB-3), one shared data owner: rather than a second `LibraryViewModel`
    /// instance per tab (which would need its own `allBooks`/`collections` fetch and its
    /// own explicit refresh-propagation to the other tab after every mutation), this
    /// single view model keeps ONE `allBooks`/`collections` cache and gives each tab only
    /// its own small, cheap-to-duplicate `LibraryFilterState` (which chips are toggled,
    /// what's typed into search) plus its own derived `filteredBooks`. A mutation from
    /// either tab's UI (import, delete, tag/untag, collection CRUD) still only ever calls
    /// the one `refresh()` below, so both tabs' derived lists are always in sync with no
    /// separate propagation step to forget.
    var booksFilterState = LibraryFilterState() {
        didSet { recomputeFilteredBooks(for: .books) }
    }
    var audioFilterState = LibraryFilterState() {
        didSet { recomputeFilteredBooks(for: .audio) }
    }

    private var filteredBooksByTab: [LibraryTab: [Book]] = [.books: [], .audio: []]

    /// Surfaced by the view as an alert -- collection-name conflicts and deletion
    /// failures are never swallowed (same discipline the importer applies to file
    /// failures).
    var errorMessage: String?

    /// The book currently filling the screen in `LibraryView`'s `.fullScreenCover`, or
    /// `nil` when the library itself is showing. This is the router for the reader/player
    /// presentation: a book's reader/player must never share the screen with the
    /// collections sidebar (user requirement), so presentation is driven by this single
    /// piece of state rather than push-navigation inside the split view's detail column
    /// (which is what let the sidebar stay visible alongside an open book previously).
    private(set) var openedBook: Book?

    var isImporting: Bool { importCoordinator.isImporting }
    var lastImportReport: ImportReport? { importCoordinator.lastReport }

    /// This tab's current filtered/searched book list (PB-3).
    func filteredBooks(for tab: LibraryTab) -> [Book] {
        filteredBooksByTab[tab] ?? []
    }

    func filterState(for tab: LibraryTab) -> LibraryFilterState {
        switch tab {
        case .books: return booksFilterState
        case .audio: return audioFilterState
        }
    }

    /// True exactly for a tab's first-run empty state (DW-3.5, now format-scoped per tab,
    /// PB-3): that tab's format has no books at all, independent of any active filter.
    func isLibraryEmpty(for tab: LibraryTab) -> Bool {
        !allBooks.contains { tab.formats.contains($0.format) }
    }

    /// True for a tab's zero-match empty state (DW-3.5): that tab has books, but the
    /// active filter/search combination matches none of them.
    func isZeroMatch(for tab: LibraryTab) -> Bool {
        !isLibraryEmpty(for: tab) && filteredBooks(for: tab).isEmpty
    }

    init(store: LibraryStore, importCoordinator: ImportCoordinator, playback: PlaybackService) {
        self.store = store
        self.importCoordinator = importCoordinator
        self.playback = playback
        refresh()
    }

    /// Re-fetches books and collections from the store and re-applies both tabs' filters.
    /// Called after every mutating action, so an import/delete/tag made from either tab is
    /// immediately reflected in both (PB-4: an audiobook imported while on the Books tab
    /// must already be there when the user switches to Audio).
    func refresh() {
        allBooks = store.allBooks()
        collections = store.allCollections()
        for tab in LibraryTab.allCases { recomputeFilteredBooks(for: tab) }
    }

    private func recomputeFilteredBooks(for tab: LibraryTab) {
        var filter = filterState(for: tab).libraryFilter
        filter.formats = tab.formats
        filteredBooksByTab[tab] = store.books(filter: filter)
    }

    // MARK: - Import

    func importFiles(_ urls: [URL]) async {
        await importCoordinator.importFiles(urls)
        refresh()
    }

    func dismissImportReport() {
        importCoordinator.clearLastReport()
    }

    // MARK: - Collection CRUD (DW-3.2)

    func createCollection(name: String) {
        do {
            try store.createCollection(name: name)
            refresh()
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    func renameCollection(_ collection: BookCollection, to name: String) {
        do {
            try store.renameCollection(collection, to: name)
            refresh()
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    /// Irreversible (DW-3.2/DW-3.6 rollback note): the caller confirms with the user
    /// before calling this.
    func deleteCollection(_ collection: BookCollection) {
        do {
            let id = collection.id
            try store.deleteCollection(collection)
            // A deleted collection can't stay "active" in either tab's filter -- both are
            // scoped to the same shared collections list (PB-3).
            booksFilterState.remove(id)
            audioFilterState.remove(id)
            refresh()
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    // MARK: - Tag / untag (DW-3.2: a book can belong to several collections at once)

    func addBook(_ book: Book, to collection: BookCollection) {
        do {
            try store.addBook(book, to: collection)
            refresh()
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    func removeBook(_ book: Book, from collection: BookCollection) {
        do {
            try store.removeBook(book, from: collection)
            refresh()
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    // MARK: - Deletion (DW-3.6)

    /// Irreversible: the caller confirms with the user before calling this.
    func deleteBook(_ book: Book) {
        do {
            try BookDeleter.delete(book, from: store)
            refresh()
        } catch {
            errorMessage = "Couldn't delete \"\(book.title)\": \(error.localizedDescription)"
        }
    }

    // MARK: - Reader/player presentation (fullscreen, no sidebar)

    /// Opens `book`'s reader/player fullscreen. Called from `BookCell` in place of the
    /// former `NavigationLink(value: book)` push.
    func openBook(_ book: Book) {
        openedBook = book
    }

    /// Dismisses the fullscreen reader/player and returns to the library exactly as it
    /// was -- both tabs' filter states and filtered lists are untouched by this call, so
    /// active filters, search text, and the grid's own scroll position (held by SwiftUI,
    /// not this view model) survive the round trip unchanged.
    func closeBook() {
        openedBook = nil
    }

    // MARK: - Error messages

    private static func message(for error: Error) -> String {
        switch error {
        case LibraryError.emptyCollectionName:
            return "Collection name can't be empty."
        case LibraryError.duplicateCollectionName(let name):
            return "A collection named \"\(name)\" already exists."
        default:
            return error.localizedDescription
        }
    }
}

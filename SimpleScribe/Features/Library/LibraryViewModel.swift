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
    private(set) var filteredBooks: [Book] = []
    private(set) var collections: [BookCollection] = []

    var filterState = LibraryFilterState() {
        didSet { recomputeFilteredBooks() }
    }

    /// Surfaced by the view as an alert -- collection-name conflicts and deletion
    /// failures are never swallowed (same discipline the importer applies to file
    /// failures).
    var errorMessage: String?

    var isImporting: Bool { importCoordinator.isImporting }
    var lastImportReport: ImportReport? { importCoordinator.lastReport }

    /// True exactly for the first-run empty state (DW-3.5): the whole library is empty,
    /// independent of any active filter.
    var isLibraryEmpty: Bool { allBooks.isEmpty }

    /// True for the zero-match empty state (DW-3.5): there are books, but the active
    /// filter/search combination matches none of them.
    var isZeroMatch: Bool { !allBooks.isEmpty && filteredBooks.isEmpty }

    init(store: LibraryStore, importCoordinator: ImportCoordinator, playback: PlaybackService) {
        self.store = store
        self.importCoordinator = importCoordinator
        self.playback = playback
        refresh()
    }

    /// Re-fetches books and collections from the store and re-applies the current
    /// filter. Called after every mutating action.
    func refresh() {
        allBooks = store.allBooks()
        collections = store.allCollections()
        recomputeFilteredBooks()
    }

    private func recomputeFilteredBooks() {
        filteredBooks = store.books(filter: filterState.libraryFilter)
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
            filterState.remove(id) // a deleted collection can't stay "active" in the filter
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

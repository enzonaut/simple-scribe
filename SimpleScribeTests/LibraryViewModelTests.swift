import XCTest
import SwiftData
import SimpleScribeCore
@testable import SimpleScribe

/// `LibraryViewModel` shipped without dedicated tests (its query/filter/collection/delete
/// paths were previously only covered indirectly through `LibraryStore`/`BookDeleter`
/// unit tests and manual UI checks). This suite exercises the view model itself, over the
/// same in-memory `ModelContainer` pattern the other view-model-adjacent suites use
/// (`PositionAutosaverTests`, `PlaybackServiceTests`), so the "view-model-level fetch + in-
/// memory filter" design the type's own doc comment describes is actually proven.
@MainActor
final class LibraryViewModelTests: XCTestCase {
    private var container: ModelContainer!
    private var viewModel: LibraryViewModel!

    override func setUpWithError() throws {
        container = try LibrarySchema.makeInMemoryContainer()
        viewModel = try makeViewModel()
    }

    override func tearDown() {
        viewModel = nil
        container = nil
    }

    private func makeViewModel() throws -> LibraryViewModel {
        let store = LibraryStore(container: container)
        let importCoordinator = ImportCoordinator(modelContainer: container)
        let playback = PlaybackService(store: store)
        return LibraryViewModel(store: store, importCoordinator: importCoordinator, playback: playback)
    }

    /// Inserts a book directly through a fresh context over the same container -- mirrors
    /// `PositionAutosaverTests`'/`LibraryStoreFilterTests`' pattern: exercising query/filter
    /// behavior doesn't need a real imported file on disk, only a persisted `Book`.
    @discardableResult
    private func insertBook(_ title: String, in collections: [BookCollection] = []) -> Book {
        let context = ModelContext(container)
        let book = Book(title: title, format: .epub, relativePath: "\(title).epub", collections: collections)
        context.insert(book)
        try? context.save()
        return book
    }

    // MARK: - Filter state changes refresh the book list through LibraryStore

    func test_setting_filterState_recomputes_filteredBooks_through_the_store() throws {
        let fiction = try viewModel.store.createCollection(name: "Fiction")
        insertBook("A", in: [fiction])
        insertBook("B")
        viewModel.refresh()
        XCTAssertEqual(Set(viewModel.allBooks.map(\.title)), ["A", "B"])
        XCTAssertEqual(Set(viewModel.filteredBooks.map(\.title)), ["A", "B"], "no active filter shows everything")

        var state = LibraryFilterState()
        state.cycle(fiction.id) // -> include
        viewModel.filterState = state

        XCTAssertEqual(viewModel.filteredBooks.map(\.title), ["A"], "filteredBooks must reflect LibraryStore's include semantics for the new filter")
    }

    func test_filterState_exclude_removes_matching_books_from_filteredBooks() throws {
        let dnf = try viewModel.store.createCollection(name: "DidNotFinish")
        insertBook("A", in: [dnf])
        insertBook("B")
        viewModel.refresh()

        var state = LibraryFilterState()
        state.cycle(dnf.id) // -> include
        state.cycle(dnf.id) // -> exclude
        viewModel.filterState = state

        XCTAssertEqual(viewModel.filteredBooks.map(\.title), ["B"])
    }

    // MARK: - Search composes with filters

    func test_search_text_narrows_within_the_active_collection_filter() throws {
        let fiction = try viewModel.store.createCollection(name: "Fiction")
        insertBook("Dune", in: [fiction])
        insertBook("Foundation", in: [fiction])
        insertBook("Neuromancer") // not in Fiction
        viewModel.refresh()

        var state = LibraryFilterState()
        state.cycle(fiction.id) // -> include
        state.search = "dune"
        viewModel.filterState = state

        XCTAssertEqual(viewModel.filteredBooks.map(\.title), ["Dune"], "search composes with (narrows further than) the collection filter, not just replaces it")
    }

    func test_blank_search_applies_no_filter() throws {
        insertBook("Dune")
        insertBook("Foundation")
        viewModel.refresh()

        var state = LibraryFilterState()
        state.search = "   "
        viewModel.filterState = state

        XCTAssertEqual(Set(viewModel.filteredBooks.map(\.title)), ["Dune", "Foundation"])
    }

    // MARK: - Empty-state flags

    func test_isLibraryEmpty_and_isZeroMatch_reflect_allBooks_vs_filteredBooks() throws {
        XCTAssertTrue(viewModel.isLibraryEmpty)
        XCTAssertFalse(viewModel.isZeroMatch)

        insertBook("Dune")
        viewModel.refresh()
        XCTAssertFalse(viewModel.isLibraryEmpty)
        XCTAssertFalse(viewModel.isZeroMatch)

        var state = LibraryFilterState()
        state.search = "nonexistent title"
        viewModel.filterState = state
        XCTAssertFalse(viewModel.isLibraryEmpty, "the library itself is not empty")
        XCTAssertTrue(viewModel.isZeroMatch, "there are books, but none match the active filter")
    }

    // MARK: - Collection CRUD

    func test_createCollection_adds_it_and_refreshes_collections() {
        viewModel.createCollection(name: "Fiction")
        XCTAssertEqual(viewModel.collections.map(\.name), ["Fiction"])
        XCTAssertNil(viewModel.errorMessage)
    }

    func test_createCollection_with_duplicate_name_sets_errorMessage_and_does_not_duplicate() {
        viewModel.createCollection(name: "Fiction")
        viewModel.createCollection(name: "Fiction")

        XCTAssertEqual(viewModel.collections.count, 1, "a duplicate-name create must not add a second collection")
        XCTAssertEqual(viewModel.errorMessage, "A collection named \"Fiction\" already exists.")
    }

    func test_createCollection_with_blank_name_sets_errorMessage() {
        viewModel.createCollection(name: "   ")
        XCTAssertTrue(viewModel.collections.isEmpty)
        XCTAssertEqual(viewModel.errorMessage, "Collection name can't be empty.")
    }

    func test_renameCollection_updates_the_name_and_refreshes() throws {
        viewModel.createCollection(name: "Fiction")
        let collection = try XCTUnwrap(viewModel.collections.first)

        viewModel.renameCollection(collection, to: "Sci-Fi")

        XCTAssertEqual(viewModel.collections.map(\.name), ["Sci-Fi"])
        XCTAssertNil(viewModel.errorMessage)
    }

    func test_deleteCollection_removes_it_and_clears_it_from_the_active_filter() throws {
        viewModel.createCollection(name: "Fiction")
        let collection = try XCTUnwrap(viewModel.collections.first)
        var state = LibraryFilterState()
        state.cycle(collection.id) // -> include
        viewModel.filterState = state
        XCTAssertEqual(viewModel.filterState.state(for: collection.id), .include)

        viewModel.deleteCollection(collection)

        XCTAssertTrue(viewModel.collections.isEmpty)
        XCTAssertEqual(viewModel.filterState.state(for: collection.id), .none, "a deleted collection must not stay 'active' in the filter")
    }

    func test_addBook_and_removeBook_tag_and_untag_the_book() throws {
        viewModel.createCollection(name: "Fiction")
        let collection = try XCTUnwrap(viewModel.collections.first)
        let book = insertBook("Dune")
        viewModel.refresh()
        let trackedBook = try XCTUnwrap(viewModel.allBooks.first { $0.id == book.id })

        viewModel.addBook(trackedBook, to: collection)
        XCTAssertEqual(viewModel.allBooks.first { $0.id == book.id }?.collections.map(\.id), [collection.id])

        viewModel.removeBook(trackedBook, from: collection)
        XCTAssertEqual(viewModel.allBooks.first { $0.id == book.id }?.collections, [])
    }

    // MARK: - Reader/player router (FS-1/FS-2: fullscreen presentation, no sidebar)

    func test_FS_2_openBook_sets_openedBook_to_the_given_book() {
        let book = insertBook("Dune")
        viewModel.refresh()

        XCTAssertNil(viewModel.openedBook, "precondition: library shows with no book open")
        viewModel.openBook(book)
        XCTAssertEqual(viewModel.openedBook?.id, book.id)
    }

    func test_FS_2_closeBook_clears_openedBook() {
        let book = insertBook("Dune")
        viewModel.refresh()
        viewModel.openBook(book)

        viewModel.closeBook()

        XCTAssertNil(viewModel.openedBook)
    }

    func test_FS_2_opening_and_closing_a_book_leaves_filterState_and_filteredBooks_untouched() throws {
        let fiction = try viewModel.store.createCollection(name: "Fiction")
        let dune = insertBook("Dune", in: [fiction])
        insertBook("Neuromancer")
        viewModel.refresh()

        var state = LibraryFilterState()
        state.cycle(fiction.id) // -> include
        state.search = "dun"
        viewModel.filterState = state
        let expectedFiltered = viewModel.filteredBooks.map(\.title)

        viewModel.openBook(dune)
        viewModel.closeBook()

        XCTAssertEqual(viewModel.filterState.state(for: fiction.id), .include, "the active collection filter must survive an open/close round trip")
        XCTAssertEqual(viewModel.filterState.search, "dun", "typed search text must survive an open/close round trip")
        XCTAssertEqual(viewModel.filteredBooks.map(\.title), expectedFiltered, "the filtered book list itself must be unaffected by opening/closing a reader")
    }

    // MARK: - deleteBook delegates to BookDeleter

    func test_deleteBook_removes_the_record_and_the_on_disk_container_file_via_BookDeleter() async throws {
        // A real imported book (not a directly-inserted stub) so a container file
        // genuinely exists on disk -- proving deleteBook reaches BookDeleter (which
        // removes both the record and the file), not just LibraryStore.deleteBook
        // (which only removes the record). Mirrors BookDeleterTests' own precondition.
        let importer = BookImporter(modelContainer: container)
        let report = await importer.importFiles([Fixtures.url("sample.pdf")])
        let imported = try XCTUnwrap(report.imported.first)
        viewModel.refresh()
        let book = try XCTUnwrap(viewModel.allBooks.first { $0.id == imported.id })

        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileURL = documents.appendingPathComponent(book.relativePath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path), "precondition: the imported file must exist on disk")

        viewModel.deleteBook(book)

        XCTAssertTrue(viewModel.allBooks.isEmpty, "the record must be gone")
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path), "the on-disk container file must be gone too -- proves BookDeleter (not just LibraryStore.deleteBook) was used")
        XCTAssertNil(viewModel.errorMessage)
    }
}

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
        XCTAssertEqual(Set(viewModel.filteredBooks(for: .books).map(\.title)), ["A", "B"], "no active filter shows everything (both are epub, so both are in the Books tab scope)")

        var state = LibraryFilterState()
        state.toggleInclude(fiction.id) // -> include
        viewModel.booksFilterState = state

        XCTAssertEqual(viewModel.filteredBooks(for: .books).map(\.title), ["A"], "filteredBooks must reflect LibraryStore's include semantics for the new filter")
    }

    func test_filterState_exclude_removes_matching_books_from_filteredBooks() throws {
        let dnf = try viewModel.store.createCollection(name: "DidNotFinish")
        insertBook("A", in: [dnf])
        insertBook("B")
        viewModel.refresh()

        var state = LibraryFilterState()
        state.toggleExclude(dnf.id) // -> exclude, via the context-menu action
        viewModel.booksFilterState = state

        XCTAssertEqual(viewModel.filteredBooks(for: .books).map(\.title), ["B"])
    }

    // MARK: - Search composes with filters

    func test_search_text_narrows_within_the_active_collection_filter() throws {
        let fiction = try viewModel.store.createCollection(name: "Fiction")
        insertBook("Dune", in: [fiction])
        insertBook("Foundation", in: [fiction])
        insertBook("Neuromancer") // not in Fiction
        viewModel.refresh()

        var state = LibraryFilterState()
        state.toggleInclude(fiction.id) // -> include
        state.search = "dune"
        viewModel.booksFilterState = state

        XCTAssertEqual(viewModel.filteredBooks(for: .books).map(\.title), ["Dune"], "search composes with (narrows further than) the collection filter, not just replaces it")
    }

    func test_blank_search_applies_no_filter() throws {
        insertBook("Dune")
        insertBook("Foundation")
        viewModel.refresh()

        var state = LibraryFilterState()
        state.search = "   "
        viewModel.booksFilterState = state

        XCTAssertEqual(Set(viewModel.filteredBooks(for: .books).map(\.title)), ["Dune", "Foundation"])
    }

    // MARK: - Empty-state flags

    func test_isLibraryEmpty_and_isZeroMatch_reflect_allBooks_vs_filteredBooks() throws {
        XCTAssertTrue(viewModel.isLibraryEmpty(for: .books))
        XCTAssertFalse(viewModel.isZeroMatch(for: .books))

        insertBook("Dune")
        viewModel.refresh()
        XCTAssertFalse(viewModel.isLibraryEmpty(for: .books))
        XCTAssertFalse(viewModel.isZeroMatch(for: .books))

        var state = LibraryFilterState()
        state.search = "nonexistent title"
        viewModel.booksFilterState = state
        XCTAssertFalse(viewModel.isLibraryEmpty(for: .books), "the library itself is not empty")
        XCTAssertTrue(viewModel.isZeroMatch(for: .books), "there are books, but none match the active filter")
    }

    // MARK: - PB-3: tab format scoping

    func test_PB_3_books_tab_shows_only_pdf_and_epub() throws {
        let context = ModelContext(container)
        let pdf = Book(title: "A PDF", format: .pdf, relativePath: "a.pdf")
        let epub = Book(title: "An EPUB", format: .epub, relativePath: "b.epub")
        let audiobook = Book(title: "An Audiobook", format: .audiobook, relativePath: "c.m4b")
        [pdf, epub, audiobook].forEach(context.insert)
        try context.save()
        viewModel.refresh()

        XCTAssertEqual(Set(viewModel.filteredBooks(for: .books).map(\.title)), ["A PDF", "An EPUB"])
        XCTAssertEqual(viewModel.filteredBooks(for: .audio).map(\.title), ["An Audiobook"])
    }

    func test_PB_3_each_tab_has_its_own_independent_filter_and_search_state() throws {
        let context = ModelContext(container)
        let epub = Book(title: "Dune", format: .epub, relativePath: "dune.epub")
        let audiobook = Book(title: "Dune", format: .audiobook, relativePath: "dune.m4b")
        [epub, audiobook].forEach(context.insert)
        try context.save()
        viewModel.refresh()

        var booksState = LibraryFilterState()
        booksState.search = "dune"
        viewModel.booksFilterState = booksState

        // Setting the Books tab's search must not affect the Audio tab's own state.
        XCTAssertEqual(viewModel.audioFilterState.search, "")
        XCTAssertEqual(viewModel.filteredBooks(for: .audio).map(\.title), ["Dune"], "Audio tab is unaffected by the Books tab's search")
        XCTAssertEqual(viewModel.filteredBooks(for: .books).map(\.title), ["Dune"])
    }

    func test_PB_3_isLibraryEmpty_is_scoped_per_tab() throws {
        let context = ModelContext(container)
        let pdf = Book(title: "A PDF", format: .pdf, relativePath: "a.pdf")
        context.insert(pdf)
        try context.save()
        viewModel.refresh()

        XCTAssertFalse(viewModel.isLibraryEmpty(for: .books), "Books tab has a PDF")
        XCTAssertTrue(viewModel.isLibraryEmpty(for: .audio), "Audio tab has no audiobooks yet")
    }

    func test_PB_4_refresh_after_import_updates_both_tabs_derived_lists() async throws {
        // Mirrors PB-4: an import from either tab must land the book in the right tab
        // immediately, with no separate propagation step to remember.
        let importer = BookImporter(modelContainer: container)
        _ = await importer.importFiles([Fixtures.url("book.m4b")])
        viewModel.refresh()

        XCTAssertEqual(viewModel.filteredBooks(for: .audio).count, 1)
        XCTAssertTrue(viewModel.filteredBooks(for: .books).isEmpty)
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
        state.toggleInclude(collection.id) // -> include
        viewModel.booksFilterState = state
        XCTAssertEqual(viewModel.booksFilterState.state(for: collection.id), .include)

        viewModel.deleteCollection(collection)

        XCTAssertTrue(viewModel.collections.isEmpty)
        XCTAssertEqual(viewModel.booksFilterState.state(for: collection.id), .none, "a deleted collection must not stay 'active' in the filter")
    }

    func test_PB_3_deleteCollection_clears_it_from_both_tabs_filters() throws {
        viewModel.createCollection(name: "Fiction")
        let collection = try XCTUnwrap(viewModel.collections.first)
        var books = LibraryFilterState()
        books.toggleInclude(collection.id) // -> include
        viewModel.booksFilterState = books
        var audio = LibraryFilterState()
        audio.toggleInclude(collection.id) // -> include
        viewModel.audioFilterState = audio

        viewModel.deleteCollection(collection)

        XCTAssertEqual(viewModel.booksFilterState.state(for: collection.id), .none)
        XCTAssertEqual(viewModel.audioFilterState.state(for: collection.id), .none)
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
        state.toggleInclude(fiction.id) // -> include
        state.search = "dun"
        viewModel.booksFilterState = state
        let expectedFiltered = viewModel.filteredBooks(for: .books).map(\.title)

        viewModel.openBook(dune)
        viewModel.closeBook()

        XCTAssertEqual(viewModel.booksFilterState.state(for: fiction.id), .include, "the active collection filter must survive an open/close round trip")
        XCTAssertEqual(viewModel.booksFilterState.search, "dun", "typed search text must survive an open/close round trip")
        XCTAssertEqual(viewModel.filteredBooks(for: .books).map(\.title), expectedFiltered, "the filtered book list itself must be unaffected by opening/closing a reader")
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

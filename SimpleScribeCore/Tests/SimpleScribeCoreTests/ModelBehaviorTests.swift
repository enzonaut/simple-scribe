import XCTest
import SwiftData
@testable import SimpleScribeCore

/// Coverage beyond the DW floor: value-type behavior, collection CRUD rules,
/// tag/untag idempotence, and the relative-path invariant.
@MainActor
final class ModelBehaviorTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var store: LibraryStore!

    override func setUpWithError() throws {
        container = try LibrarySchema.makeInMemoryContainer()
        context = ModelContext(container)
        store = LibraryStore(context: context)
    }

    override func tearDown() {
        store = nil; context = nil; container = nil
    }

    @discardableResult
    private func makeBook(_ title: String) -> Book {
        let book = Book(title: title, format: .audiobook, relativePath: "\(title).m4b")
        context.insert(book)
        try? context.save()
        return book
    }

    func test_position_state_round_trips() throws {
        let book = makeBook("A")
        book.position = PositionState(locator: "epubcfi(/6/4!/4/2)", progress: 0.42)
        try context.save()

        let fresh = LibraryStore(context: ModelContext(container))
        let fetched = try XCTUnwrap(fresh.allBooks().first)
        XCTAssertEqual(fetched.position.locator, "epubcfi(/6/4!/4/2)")
        XCTAssertEqual(fetched.position.progress, 0.42, accuracy: 0.0001)
    }

    func test_position_progress_is_clamped() {
        XCTAssertEqual(PositionState(locator: "x", progress: 1.5).progress, 1.0)
        XCTAssertEqual(PositionState(locator: "x", progress: -0.5).progress, 0.0)
    }

    func test_format_accessor_maps_raw_value() {
        let book = makeBook("A")
        XCTAssertEqual(book.format, .audiobook)
        book.format = .pdf
        XCTAssertEqual(book.formatRaw, "pdf")
    }

    func test_relative_path_is_stored_verbatim_not_absolutized() {
        let book = makeBook("A")
        XCTAssertFalse(book.relativePath.hasPrefix("/"), "path must be container-relative, never absolute")
    }

    func test_createCollection_rejects_duplicate_name_case_insensitively() throws {
        try store.createCollection(name: "Fiction")
        XCTAssertThrowsError(try store.createCollection(name: "fiction")) { error in
            XCTAssertEqual(error as? LibraryError, .duplicateCollectionName("fiction"))
        }
    }

    func test_createCollection_rejects_blank_name() {
        XCTAssertThrowsError(try store.createCollection(name: "   ")) { error in
            XCTAssertEqual(error as? LibraryError, .emptyCollectionName)
        }
    }

    func test_createCollection_trims_name() throws {
        let c = try store.createCollection(name: "  Fiction  ")
        XCTAssertEqual(c.name, "Fiction")
    }

    func test_renameCollection_enforces_uniqueness_but_allows_noop() throws {
        let fiction = try store.createCollection(name: "Fiction")
        try store.createCollection(name: "History")

        XCTAssertThrowsError(try store.renameCollection(fiction, to: "History"))
        XCTAssertNoThrow(try store.renameCollection(fiction, to: "Fiction")) // same name is fine
        XCTAssertNoThrow(try store.renameCollection(fiction, to: "Sci-Fi"))
        XCTAssertEqual(fiction.name, "Sci-Fi")
    }

    func test_addBook_is_idempotent() throws {
        let fiction = try store.createCollection(name: "Fiction")
        let book = makeBook("A")
        try store.addBook(book, to: fiction)
        try store.addBook(book, to: fiction)
        XCTAssertEqual(book.collections.count, 1)
    }

    func test_removeBook_untags_without_deleting_book() throws {
        let fiction = try store.createCollection(name: "Fiction")
        let book = makeBook("A")
        try store.addBook(book, to: fiction)
        try store.removeBook(book, from: fiction)

        XCTAssertTrue(book.collections.isEmpty)
        XCTAssertEqual(store.allBooks().map(\.title), ["A"], "book remains after untag")
    }

    func test_allBooks_sorted_newest_first() {
        let old = Book(title: "Old", format: .pdf, relativePath: "old.pdf", addedAt: Date(timeIntervalSince1970: 100))
        let new = Book(title: "New", format: .pdf, relativePath: "new.pdf", addedAt: Date(timeIntervalSince1970: 200))
        context.insert(old); context.insert(new)
        try? context.save()
        XCTAssertEqual(store.allBooks().map(\.title), ["New", "Old"])
    }
}

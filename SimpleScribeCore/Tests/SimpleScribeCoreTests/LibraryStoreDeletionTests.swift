import XCTest
import SwiftData
@testable import SimpleScribeCore

/// DW-3.6 (Core half): deleting a book removes its record. The on-disk file removal
/// half lives in the app target's `BookDeleterTests` (Core has no knowledge of the
/// `Books/<hash>/...` container convention).
@MainActor
final class LibraryStoreDeletionTests: XCTestCase {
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
    private func makeBook(_ title: String, in collections: [BookCollection] = []) -> Book {
        let book = Book(title: title, format: .epub, relativePath: "\(title).epub", collections: collections)
        context.insert(book)
        try? context.save()
        return book
    }

    func test_DW_3_6_delete_removes_book_from_library() throws {
        let book = makeBook("Dune")
        makeBook("Foundation") // survives

        try store.deleteBook(book)

        let fresh = LibraryStore(context: ModelContext(container))
        XCTAssertEqual(fresh.allBooks().map(\.title), ["Foundation"])
    }

    func test_DW_3_6_delete_removes_book_from_its_collections() throws {
        let fiction = try store.createCollection(name: "Fiction")
        let book = makeBook("Dune", in: [fiction])

        try store.deleteBook(book)

        let fresh = LibraryStore(context: ModelContext(container))
        let fetchedFiction = try XCTUnwrap(fresh.allCollections().first)
        XCTAssertTrue(fetchedFiction.books.isEmpty, "the collection survives, but no longer references the deleted book")
    }

    func test_DW_3_6_delete_persists_across_a_fresh_context() throws {
        let book = makeBook("Dune")
        try store.deleteBook(book)

        // Re-fetch through a brand-new context on the same container to prove the
        // deletion was actually saved, not just reflected in this context's cache.
        let fresh = LibraryStore(context: ModelContext(container))
        XCTAssertTrue(fresh.allBooks().isEmpty)
    }
}

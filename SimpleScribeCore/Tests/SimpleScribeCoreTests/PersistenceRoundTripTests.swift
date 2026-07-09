import XCTest
import SwiftData
@testable import SimpleScribeCore

/// DW-1.3: many-to-many round-trips; deleting a collection keeps its books.
@MainActor
final class PersistenceRoundTripTests: XCTestCase {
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
        let book = Book(title: title, format: .epub, relativePath: "\(title).epub")
        context.insert(book)
        try? context.save()
        return book
    }

    func test_DW_1_3_many_to_many_round_trip() throws {
        let fiction = try store.createCollection(name: "Fiction")
        let book = makeBook("Dune")
        try store.addBook(book, to: fiction)

        // Re-fetch through a fresh context on the same store to prove persistence, not memory.
        let fresh = LibraryStore(context: ModelContext(container))
        let fetched = try XCTUnwrap(fresh.allBooks().first)
        XCTAssertEqual(fetched.title, "Dune")
        XCTAssertEqual(fetched.collections.map(\.name), ["Fiction"])

        let fetchedCollection = try XCTUnwrap(fresh.allCollections().first)
        XCTAssertEqual(fetchedCollection.books.map(\.title), ["Dune"], "inverse relationship round-trips")
    }

    func test_DW_1_3_book_in_multiple_collections() throws {
        let fiction = try store.createCollection(name: "Fiction")
        let favorites = try store.createCollection(name: "Favorites")
        let book = makeBook("Dune")
        try store.addBook(book, to: fiction)
        try store.addBook(book, to: favorites)

        let fresh = LibraryStore(context: ModelContext(container))
        let fetched = try XCTUnwrap(fresh.allBooks().first)
        XCTAssertEqual(Set(fetched.collections.map(\.name)), ["Fiction", "Favorites"])
    }

    func test_DW_1_3_deleting_collection_keeps_books() throws {
        let fiction = try store.createCollection(name: "Fiction")
        let book = makeBook("Dune")
        try store.addBook(book, to: fiction)

        try store.deleteCollection(fiction)

        let fresh = LibraryStore(context: ModelContext(container))
        XCTAssertEqual(fresh.allBooks().map(\.title), ["Dune"], "book must survive collection deletion")
        XCTAssertTrue(fresh.allCollections().isEmpty, "collection is gone")
    }

    func test_DW_1_3_deleting_collection_detaches_from_book() throws {
        let fiction = try store.createCollection(name: "Fiction")
        let favorites = try store.createCollection(name: "Favorites")
        let book = makeBook("Dune")
        try store.addBook(book, to: fiction)
        try store.addBook(book, to: favorites)

        try store.deleteCollection(fiction)

        let fresh = LibraryStore(context: ModelContext(container))
        let fetched = try XCTUnwrap(fresh.allBooks().first)
        XCTAssertEqual(fetched.collections.map(\.name), ["Favorites"], "only the deleted tag detaches")
    }
}

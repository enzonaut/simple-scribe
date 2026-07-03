import XCTest
import SwiftData
@testable import SimpleScribeCore

/// DW-1.2: search semantics (case/diacritic-insensitive, matches author, composes with filters).
@MainActor
final class LibraryStoreSearchTests: XCTestCase {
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
    private func makeBook(_ title: String, author: String? = nil, in collections: [BookCollection] = []) -> Book {
        let book = Book(title: title, author: author, format: .pdf, relativePath: "\(title).pdf", collections: collections)
        context.insert(book)
        try? context.save()
        return book
    }

    func test_DW_1_2_search_case_insensitive() {
        makeBook("The Great Gatsby")
        makeBook("Moby Dick")

        let result = store.books(filter: LibraryFilter(search: "gatsby"))
        XCTAssertEqual(result.map(\.title), ["The Great Gatsby"])
    }

    func test_DW_1_2_search_diacritic_insensitive() {
        makeBook("Les Misérables")

        // Query without the accent must still match the accented title...
        XCTAssertEqual(store.books(filter: LibraryFilter(search: "miserables")).count, 1)
        // ...and the accented query matches too.
        XCTAssertEqual(store.books(filter: LibraryFilter(search: "misérables")).count, 1)
    }

    func test_DW_1_2_search_matches_author() {
        makeBook("Untitled", author: "Gabriel García Márquez")

        XCTAssertEqual(store.books(filter: LibraryFilter(search: "garcia marquez")).count, 1)
    }

    func test_DW_1_2_search_composes_with_filters() throws {
        let fiction = try store.createCollection(name: "Fiction")
        makeBook("Dune", author: "Herbert", in: [fiction])
        makeBook("Dune Messiah", author: "Herbert") // matches search but not include

        let result = store.books(filter: LibraryFilter(include: [fiction.id], search: "dune"))
        XCTAssertEqual(result.map(\.title), ["Dune"])
    }

    func test_DW_1_2_empty_search_no_filter() {
        makeBook("A"); makeBook("B")
        XCTAssertEqual(store.books(filter: LibraryFilter(search: "")).count, 2)
    }

    func test_DW_1_2_whitespace_search_no_filter() {
        makeBook("A"); makeBook("B")
        XCTAssertEqual(store.books(filter: LibraryFilter(search: "   ")).count, 2)
    }

    func test_search_trims_surrounding_whitespace() {
        makeBook("The Great Gatsby")
        XCTAssertEqual(store.books(filter: LibraryFilter(search: "  gatsby  ")).count, 1)
    }

    func test_search_no_match_returns_empty() {
        makeBook("A")
        XCTAssertTrue(store.books(filter: LibraryFilter(search: "zzzz")).isEmpty)
    }
}

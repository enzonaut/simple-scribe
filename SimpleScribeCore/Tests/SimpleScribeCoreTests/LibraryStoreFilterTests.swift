import XCTest
import SwiftData
@testable import SimpleScribeCore

/// DW-1.2: include/exclude semantics, including exclusion-wins and empty-include.
@MainActor
final class LibraryStoreFilterTests: XCTestCase {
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

    private func makeCollection(_ name: String) throws -> BookCollection {
        try store.createCollection(name: name)
    }

    func test_DW_1_2_empty_include_returns_all() throws {
        let fiction = try makeCollection("Fiction")
        makeBook("A", in: [fiction])
        makeBook("B")

        let result = store.books(filter: LibraryFilter()) // empty include
        XCTAssertEqual(Set(result.map(\.title)), ["A", "B"])
    }

    func test_DW_1_2_single_include_filters() throws {
        let fiction = try makeCollection("Fiction")
        makeBook("A", in: [fiction])
        makeBook("B")

        let result = store.books(filter: LibraryFilter(include: [fiction.id]))
        XCTAssertEqual(result.map(\.title), ["A"])
    }

    func test_DW_1_2_include_is_union_over_tags() throws {
        let fiction = try makeCollection("Fiction")
        let history = try makeCollection("History")
        makeBook("A", in: [fiction])
        makeBook("B", in: [history])
        makeBook("C") // in neither

        let result = store.books(filter: LibraryFilter(include: [fiction.id, history.id]))
        XCTAssertEqual(Set(result.map(\.title)), ["A", "B"]) // union, not intersection
    }

    func test_DW_1_2_exclude_removes() throws {
        let dnf = try makeCollection("DidNotFinish")
        makeBook("A", in: [dnf])
        makeBook("B")

        let result = store.books(filter: LibraryFilter(exclude: [dnf.id]))
        XCTAssertEqual(result.map(\.title), ["B"])
    }

    func test_DW_1_2_exclusion_wins_when_book_in_both() throws {
        // A single collection that is both included and excluded -> excluded.
        let fiction = try makeCollection("Fiction")
        makeBook("A", in: [fiction])

        let result = store.books(filter: LibraryFilter(include: [fiction.id], exclude: [fiction.id]))
        XCTAssertTrue(result.isEmpty, "exclusion must win over inclusion")
    }

    func test_DW_1_2_exclusion_wins_across_different_collections() throws {
        // Book is in an included collection AND a (different) excluded collection -> excluded.
        let fiction = try makeCollection("Fiction")
        let dnf = try makeCollection("DidNotFinish")
        makeBook("A", in: [fiction, dnf])
        makeBook("B", in: [fiction])

        let result = store.books(filter: LibraryFilter(include: [fiction.id], exclude: [dnf.id]))
        XCTAssertEqual(result.map(\.title), ["B"])
    }

    func test_exclude_only_with_empty_include() throws {
        let dnf = try makeCollection("DidNotFinish")
        let fiction = try makeCollection("Fiction")
        makeBook("A", in: [dnf])
        makeBook("B", in: [fiction])
        makeBook("C")

        let result = store.books(filter: LibraryFilter(exclude: [dnf.id]))
        XCTAssertEqual(Set(result.map(\.title)), ["B", "C"])
    }
}

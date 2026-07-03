import XCTest
import SwiftData
@testable import SimpleScribeCore

/// DW-4.1/DW-4.2/DW-4.5: `LibraryStore.updatePosition` is the one write path every reader
/// screen (PDF, EPUB, and eventually audio) shares. These tests prove it actually reaches
/// disk -- not just an in-memory field mutation -- using the same "fresh context on the
/// same container" idiom `PersistenceRoundTripTests` already established for DW-1.3.
@MainActor
final class PositionPersistenceTests: XCTestCase {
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
    private func makeBook(_ title: String, format: BookFormat = .pdf) -> Book {
        let book = Book(title: title, format: format, relativePath: "\(title).\(format.rawValue)")
        context.insert(book)
        try? context.save()
        return book
    }

    func test_DW_4_1_pdf_style_locator_persists_across_fresh_context() throws {
        let book = makeBook("Dune", format: .pdf)

        try store.updatePosition(PositionState(locator: "42", progress: 0.5), for: book)

        let fresh = LibraryStore(context: ModelContext(container))
        let fetched = try XCTUnwrap(fresh.allBooks().first)
        XCTAssertEqual(fetched.position.locator, "42")
        XCTAssertEqual(fetched.position.progress, 0.5)
    }

    func test_DW_4_2_epub_style_json_locator_persists_across_fresh_context() throws {
        let book = makeBook("Foundation", format: .epub)
        let jsonLocator = #"{"href":"/chapter3.xhtml","type":"application/xhtml+xml","locations":{"totalProgression":0.73}}"#

        try store.updatePosition(PositionState(locator: jsonLocator, progress: 0.73), for: book)

        let fresh = LibraryStore(context: ModelContext(container))
        let fetched = try XCTUnwrap(fresh.allBooks().first)
        XCTAssertEqual(fetched.position.locator, jsonLocator)
        XCTAssertEqual(fetched.position.progress, 0.73)
    }

    func test_position_update_overwrites_previous_position() throws {
        let book = makeBook("Dune")
        try store.updatePosition(PositionState(locator: "1", progress: 0.1), for: book)
        try store.updatePosition(PositionState(locator: "9", progress: 0.9), for: book)

        let fresh = LibraryStore(context: ModelContext(container))
        let fetched = try XCTUnwrap(fresh.allBooks().first)
        XCTAssertEqual(fetched.position.locator, "9", "the latest write wins, not the first")
        XCTAssertEqual(fetched.position.progress, 0.9)
    }

    func test_DW_4_5_progress_readable_after_update() throws {
        let book = makeBook("Dune")
        XCTAssertEqual(book.position.progress, 0, "first open starts at the beginning (boundary)")

        try store.updatePosition(PositionState(locator: "5", progress: 0.25), for: book)

        // Same instance, immediately -- this is what BookCell's ProgressView reads live.
        XCTAssertEqual(book.position.progress, 0.25)

        // A fresh fetch proves it is the persisted value, not just the in-memory object.
        let fresh = LibraryStore(context: ModelContext(container))
        XCTAssertEqual(fresh.allBooks().first?.position.progress, 0.25)
    }

    func test_updatePosition_clamps_out_of_range_progress() throws {
        let book = makeBook("Dune")
        try store.updatePosition(PositionState(locator: "1", progress: 1.7), for: book)
        XCTAssertEqual(book.position.progress, 1.0, "PositionState clamps on init; the store trusts that")
    }
}

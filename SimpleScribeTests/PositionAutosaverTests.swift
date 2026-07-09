import XCTest
import SwiftData
import SimpleScribeCore
@testable import SimpleScribe

/// Debounce/flush mechanics for `PositionAutosaver` -- the "persist on change, debounced,
/// not only on close" plan constraint (DW-4.1/DW-4.2). Uses short debounce windows so the
/// suite stays fast; margins are generous (2-3x) to avoid flakiness.
@MainActor
final class PositionAutosaverTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LibraryStore!
    private var book: Book!

    override func setUpWithError() throws {
        container = try LibrarySchema.makeInMemoryContainer()
        let insertContext = ModelContext(container)
        let newBook = Book(title: "Dune", format: .pdf, relativePath: "dune.pdf")
        insertContext.insert(newBook)
        try insertContext.save()

        // `book` must be the instance bound to `store`'s own context -- exactly how
        // production wiring works (BookGridView hands a reader screen a book it fetched
        // through the same LibraryStore it passes as `store`). A book bound to a
        // *different* context can't be persisted by this store's `context.save()`.
        store = LibraryStore(container: container)
        book = try XCTUnwrap(store.allBooks().first)
    }

    override func tearDown() {
        store = nil; book = nil; container = nil
    }

    func test_schedule_does_not_persist_before_the_debounce_window_elapses() async throws {
        let autosaver = PositionAutosaver(book: book, store: store, debounce: .milliseconds(200))
        autosaver.schedule(PositionState(locator: "3", progress: 0.3))

        try await Task.sleep(for: .milliseconds(50))

        let fresh = LibraryStore(context: ModelContext(container))
        XCTAssertEqual(fresh.allBooks().first?.position.locator, "", "must not persist before the debounce window elapses")
    }

    func test_schedule_persists_after_the_debounce_window_elapses() async throws {
        let autosaver = PositionAutosaver(book: book, store: store, debounce: .milliseconds(100))
        autosaver.schedule(PositionState(locator: "3", progress: 0.3))

        try await Task.sleep(for: .milliseconds(400))

        let fresh = LibraryStore(context: ModelContext(container))
        XCTAssertEqual(fresh.allBooks().first?.position.locator, "3")
        XCTAssertEqual(fresh.allBooks().first?.position.progress, 0.3)
    }

    func test_schedule_only_persists_the_most_recent_call() async throws {
        let autosaver = PositionAutosaver(book: book, store: store, debounce: .milliseconds(100))
        autosaver.schedule(PositionState(locator: "1", progress: 0.1))
        autosaver.schedule(PositionState(locator: "2", progress: 0.2))
        autosaver.schedule(PositionState(locator: "3", progress: 0.3))

        try await Task.sleep(for: .milliseconds(400))

        let fresh = LibraryStore(context: ModelContext(container))
        XCTAssertEqual(fresh.allBooks().first?.position.locator, "3", "only the latest scheduled position wins")
    }

    func test_flush_persists_immediately_bypassing_the_debounce() throws {
        let autosaver = PositionAutosaver(book: book, store: store, debounce: .seconds(30))
        autosaver.flush(PositionState(locator: "9", progress: 0.9))

        let fresh = LibraryStore(context: ModelContext(container))
        XCTAssertEqual(fresh.allBooks().first?.position.locator, "9")
    }

    func test_flush_wins_over_an_earlier_pending_schedule() async throws {
        let autosaver = PositionAutosaver(book: book, store: store, debounce: .milliseconds(100))
        autosaver.schedule(PositionState(locator: "1", progress: 0.1))
        autosaver.flush(PositionState(locator: "2", progress: 0.2))

        try await Task.sleep(for: .milliseconds(400))

        let fresh = LibraryStore(context: ModelContext(container))
        XCTAssertEqual(fresh.allBooks().first?.position.locator, "2", "flush cancels the earlier pending write so it can't overwrite the flushed value later")
    }
}

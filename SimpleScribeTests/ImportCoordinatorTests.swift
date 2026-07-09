import XCTest
import SwiftData
import SimpleScribeCore
@testable import SimpleScribe

/// `ImportCoordinator.importFiles` has no actor of its own (it's a plain `@MainActor`
/// class), so a second call arriving while a batch is still running -- e.g. a share-sheet
/// "Copy to" delivered mid-import -- must not start a second overlapping `BookImporter`
/// batch (which could race on `ContainerFileStore`'s hash-directory dedupe/rollback) and
/// must not silently drop the second call's files either. This suite proves the queuing
/// guard: a re-entrant call is deferred, then drained once the in-flight batch finishes.
@MainActor
final class ImportCoordinatorTests: XCTestCase {
    private var container: ModelContainer!
    private var coordinator: ImportCoordinator!

    override func setUpWithError() throws {
        container = try LibrarySchema.makeInMemoryContainer()
        coordinator = ImportCoordinator(modelContainer: container)
    }

    override func tearDown() {
        coordinator = nil
        container = nil
    }

    func test_reentrant_call_while_importing_is_queued_not_dropped() async throws {
        // A folder-of-mp3s batch (scan + hash + copy + extract of three parts) is slow
        // enough relative to the polling granularity below that it's reliably still in
        // flight when the re-entrant call arrives.
        let firstBatch = Task { await coordinator.importFiles([Fixtures.url("folder-book")]) }

        // Poll (rather than a single fixed sleep) for the first call to actually start --
        // robust to scheduler/CPU load when this suite runs alongside everything else --
        // up to a generous ceiling, so a broken guard still fails fast instead of hanging.
        for _ in 0..<200 where !coordinator.isImporting {
            try await Task.sleep(for: .milliseconds(2))
        }
        XCTAssertTrue(coordinator.isImporting, "precondition: the first batch must still be running")

        // A genuinely re-entrant call: isImporting is already true here.
        await coordinator.importFiles([Fixtures.url("sample.pdf")])
        await firstBatch.value

        XCTAssertFalse(coordinator.isImporting, "isImporting must settle back to false once every queued batch drains")

        let store = LibraryStore(container: container)
        let titles = Set(store.allBooks().map(\.title))
        XCTAssertEqual(
            titles,
            ["Part One", "SimpleScribe Test PDF"],
            "the re-entrant call's file must still be imported once the in-flight batch finishes, never silently dropped"
        )
    }

    func test_a_single_non_reentrant_call_imports_normally() async throws {
        await coordinator.importFiles([Fixtures.url("sample.pdf")])

        XCTAssertFalse(coordinator.isImporting)
        XCTAssertEqual(coordinator.lastReport?.imported.count, 1)
        XCTAssertEqual(LibraryStore(container: container).allBooks().count, 1)
    }

    func test_empty_urls_is_a_no_op_and_does_not_touch_isImporting_or_lastReport() async throws {
        await coordinator.importFiles([])

        XCTAssertFalse(coordinator.isImporting)
        XCTAssertNil(coordinator.lastReport)
    }
}

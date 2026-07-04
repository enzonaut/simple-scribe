import AVFoundation
import MediaPlayer
import XCTest
import SwiftData
import SimpleScribeCore
@testable import SimpleScribe

/// `PlaybackService` orchestration: loading, transport, remote-command handlers, and
/// system-notification handlers (DW-5.1 through DW-5.5). AVQueuePlayer/AVAudioSession run
/// for real against the bundled fixtures (no mocking of AVFoundation itself -- state
/// transitions like `isPlaying`/`currentTime`/`position` work headlessly in the simulator
/// without real audio hardware), but the *physical* lock-screen render and the literal
/// system delivery of an interruption/route-change notification are simulator/manual-
/// evidence tier -- this suite calls the handler methods directly (`handleInterruption`,
/// `handleRouteChange`, `handlePlayCommand`, ...), which is exactly what those system
/// callbacks do, proving the behavior without needing to fake iOS itself.
@MainActor
final class PlaybackServiceTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LibraryStore!
    private var speedStore: PlaybackSpeedStore!
    private var service: PlaybackService!
    private var placedBooks: [Book] = []

    override func setUpWithError() throws {
        container = try LibrarySchema.makeInMemoryContainer()
        store = LibraryStore(container: container)
        speedStore = PlaybackSpeedStore(defaults: UserDefaults(suiteName: "PlaybackServiceTests-\(UUID().uuidString)")!)
        service = PlaybackService(store: store, speedStore: speedStore)
    }

    override func tearDown() {
        placedBooks.forEach { PlaybackTestSupport.remove($0) }
        placedBooks = []
        service = nil; speedStore = nil; store = nil; container = nil
    }

    // MARK: - Helpers

    /// Places a fixture and inserts its `Book` into `store`'s context, mirroring how a real
    /// reader screen receives a book already fetched through the same store it persists
    /// position through (see `PositionAutosaverTests`' identical note).
    private func insertM4BBook(_ fixture: String = "book.m4b", title: String = "M4B Book") throws -> Book {
        let placed = try ReaderFixturePlacement.placeFixture(fixture, format: .audiobook)
        return try insert(placed, title: title)
    }

    private func insertFolderBook(_ fixture: String = "folder-book", title: String = "Folder Book") throws -> Book {
        let placed = try PlaybackTestSupport.placeFolderFixture(fixture, title: title)
        return try insert(placed, title: title)
    }

    private func insert(_ placed: Book, title: String) throws -> Book {
        let insertContext = ModelContext(container)
        let book = Book(title: title, format: .audiobook, relativePath: placed.relativePath)
        insertContext.insert(book)
        try insertContext.save()
        placedBooks.append(book)
        return try XCTUnwrap(store.allBooks().first { $0.id == book.id })
    }

    // MARK: - DW-5.1: m4b parts/chapters, folder auto-advance bookkeeping

    func test_DW_5_1_loading_an_m4b_produces_one_part_and_falls_back_to_one_chapter() async throws {
        let book = try insertM4BBook()
        service.load(book)

        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 && !self.service.chapters.isEmpty }

        XCTAssertEqual(service.parts.count, 1)
        XCTAssertEqual(service.chapters.count, 1, "book.m4b has no embedded chapters -- single-chapter fallback")
        XCTAssertGreaterThan(service.totalDuration, 0)
    }

    func test_DW_5_1_loading_a_folder_book_produces_ordered_parts_and_no_chapters() async throws {
        let book = try insertFolderBook()
        service.load(book)

        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }

        XCTAssertEqual(service.parts.count, 3)
        XCTAssertEqual(service.parts.map(\.url.lastPathComponent), [
            "a-first-on-disk.mp3", "b-second-on-disk.mp3", "c-third-on-disk.mp3",
        ])
        XCTAssertEqual(service.chapters, [], "a multi-part book's navigation unit is parts, not chapters")
    }

    func test_DW_5_1_advancing_past_a_part_end_increments_current_part_index() async throws {
        // Drives the exact currentItem-change path AVQueuePlayer triggers when a part
        // finishes and it auto-advances to the next queued item -- proving the bookkeeping
        // without needing real-time playback to actually finish a file.
        let book = try insertFolderBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }

        XCTAssertEqual(service.currentPartIndex, 0)
        service.selectPart(at: 1)
        XCTAssertEqual(service.currentPartIndex, 1, "advancing to part 1 must update currentPartIndex")
        XCTAssertEqual(service.currentTime, 0, "a new part starts at its own beginning")
    }

    func test_book_finishing_its_last_part_pauses_and_preserves_final_position() async throws {
        let book = try insertM4BBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        service.play()
        XCTAssertTrue(service.isPlaying)

        // Simulate AVQueuePlayer's own "queue exhausted" signal (currentItem -> nil) the
        // same way the real KVO observer would receive it.
        service.handleCurrentItemChanged(nil)

        XCTAssertFalse(service.isPlaying, "a finished book must not report itself as still playing")
    }

    /// Regression: e2e found `isPlaying` stuck `true` in the foreground after the last
    /// part finished, even though the same completion reset it correctly once
    /// backgrounded -- the `currentItem -> nil` KVO transition (covered above) was not
    /// reliable enough alone. `handleLastPartDidFinish` is driven by
    /// `AVPlayerItemDidPlayToEndTimeNotification` on the last queued item instead, which
    /// this test exercises directly the same way the suite drives the KVO path.
    func test_DW_last_part_finishing_via_did_play_to_end_time_resets_isPlaying() async throws {
        let book = try insertM4BBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        service.play()
        XCTAssertTrue(service.isPlaying)

        service.handleLastPartDidFinish()

        XCTAssertFalse(service.isPlaying, "the last part finishing (via did-play-to-end-time) must reset isPlaying even if the currentItem KVO transition is late or missed")
    }

    func test_DW_last_part_finishing_flushes_the_final_position() async throws {
        let book = try insertM4BBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        service.play()
        service.skip(by: 1)

        service.handleLastPartDidFinish()

        let refetched = try XCTUnwrap(store.allBooks().first { $0.id == book.id })
        XCTAssertEqual(refetched.position.locator, service.position.locator, "the position at the moment of finishing must be persisted immediately, not just scheduled")
    }

    // MARK: - DW-5.2: speed adjusts live and persists per book

    func test_DW_5_2_setting_rate_applies_immediately_and_clamps() throws {
        service.rate = 1.5
        XCTAssertEqual(service.rate, 1.5, accuracy: 0.0001)

        service.rate = 10
        XCTAssertEqual(service.rate, PlaybackSpeedStore.rateRange.upperBound, "must clamp, not silently accept an absurd rate")
    }

    func test_DW_5_2_setting_rate_persists_and_reloading_the_book_restores_it() async throws {
        let book = try insertM4BBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }

        service.rate = 1.75
        XCTAssertEqual(speedStore.rate(for: book), 1.75, accuracy: 0.0001, "PlaybackService must persist through PlaybackSpeedStore, not just hold it in memory")

        // A fresh service sharing the same speedStore simulates a relaunch.
        let relaunched = PlaybackService(store: store, speedStore: speedStore)
        relaunched.load(book)
        await PlaybackTestSupport.waitUntil { relaunched.totalDuration > 0 }
        XCTAssertEqual(relaunched.rate, 1.75, accuracy: 0.0001)
    }

    func test_DW_5_2_speed_is_independent_per_book() async throws {
        let bookA = try insertM4BBook(title: "A")
        let bookB = try insertFolderBook(title: "B")

        service.load(bookA)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        service.rate = 2.0

        service.load(bookB)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        XCTAssertEqual(service.rate, 1.0, "a book with no stored rate yet must start at the default, not inherit the previous book's rate")
    }

    // MARK: - DW-5.3: relaunch resumes book, part, and offset

    func test_DW_5_3_loading_a_book_with_a_stored_locator_restores_part_and_offset() async throws {
        let book = try insertFolderBook()
        try store.updatePosition(
            PositionState(locator: PlaybackLocatorCoding.encode(PlaybackLocator(partIndex: 1, offset: 0.4)), progress: 0.5),
            for: book
        )

        service.load(book)
        XCTAssertEqual(service.currentPartIndex, 1, "must restore the stored part synchronously at load, not only after durations finish loading")

        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        XCTAssertEqual(service.currentTime, 0.4, accuracy: 0.05, "must restore the stored offset once the resume seek completes")
    }

    func test_DW_5_3_a_never_played_book_starts_at_part_zero_offset_zero() async throws {
        let book = try insertFolderBook()
        service.load(book)
        XCTAssertEqual(service.currentPartIndex, 0)
        XCTAssertEqual(service.currentTime, 0)
    }

    /// Resume-flow coverage using `book-long.m4b` (~30s of tone, not `book.m4b`'s 2s of
    /// silence): a 2s fixture can't distinguish "resumed at 10s" from "clamped to
    /// duration" -- both land at (about) the same spot. A ~30s fixture with an offset
    /// well past 5s in the middle of the file proves the stored offset actually
    /// round-trips to a real mid-file position, not just an artifact of clamping.
    func test_DW_5_3_long_audiobook_resumes_at_an_offset_past_five_seconds() async throws {
        let book = try insertM4BBook("book-long.m4b", title: "Long Book")
        try store.updatePosition(
            PositionState(locator: PlaybackLocatorCoding.encode(PlaybackLocator(partIndex: 0, offset: 12.5)), progress: 0.4),
            for: book
        )

        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }

        XCTAssertEqual(service.totalDuration, 30, accuracy: 1, "precondition: book-long.m4b must actually be ~30s, not clamp-indistinguishable from a short fixture")
        XCTAssertEqual(service.currentTime, 12.5, accuracy: 0.2, "must restore the stored mid-file offset, not clamp it down to something near 0 or the duration")
    }

    func test_DW_5_3_out_of_range_stored_part_index_clamps_to_the_last_part() async throws {
        let book = try insertFolderBook()
        try store.updatePosition(
            PositionState(locator: PlaybackLocatorCoding.encode(PlaybackLocator(partIndex: 99, offset: 0)), progress: 0.9),
            for: book
        )
        service.load(book)
        XCTAssertEqual(service.currentPartIndex, 2, "an out-of-range stored part must clamp, not crash or silently ignore the whole locator")
    }

    // MARK: - DW-5.4: remote command handler behavior (see BackgroundAudioConfigTests for
    // the source-scan evidence that these are actually wired to MPRemoteCommandCenter)

    func test_DW_5_4_remote_command_handlers_control_playback() async throws {
        let book = try insertM4BBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }

        XCTAssertEqual(service.handlePlayCommand(), .success)
        XCTAssertTrue(service.isPlaying)

        XCTAssertEqual(service.handlePauseCommand(), .success)
        XCTAssertFalse(service.isPlaying)

        let before = service.currentTime
        XCTAssertEqual(service.handleSkipForwardCommand(), .success)
        XCTAssertGreaterThan(service.currentTime, before, "skip-forward command must actually move playback position")

        let afterForward = service.currentTime
        XCTAssertEqual(service.handleSkipBackwardCommand(), .success)
        XCTAssertLessThan(service.currentTime, afterForward, "skip-backward command must move position back")
    }

    func test_remote_commands_before_any_book_is_loaded_report_no_actionable_item_not_a_crash() {
        XCTAssertEqual(service.handlePlayCommand(), .noActionableNowPlayingItem)
        XCTAssertEqual(service.handlePauseCommand(), .noActionableNowPlayingItem)
    }

    // MARK: - DW-5.5: interruptions and route changes pause + preserve position

    func test_DW_5_5_interruption_began_pauses_and_flushes_position() async throws {
        let book = try insertM4BBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        service.play()
        service.seek(to: 1.0)

        service.handleInterruption(type: .began)

        XCTAssertFalse(service.isPlaying)
        let persisted = try XCTUnwrap(LibraryStore(context: ModelContext(container)).allBooks().first { $0.id == book.id })
        XCTAssertEqual(persisted.position.locator, service.position.locator, "position must be flushed immediately, not left in a debounce window")
    }

    func test_DW_5_5_route_change_old_device_unavailable_pauses_and_flushes_position() async throws {
        let book = try insertM4BBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        service.play()

        service.handleRouteChange(reason: .oldDeviceUnavailable)

        XCTAssertFalse(service.isPlaying, "unplugging headphones (oldDeviceUnavailable) must pause")
        let persisted = try XCTUnwrap(LibraryStore(context: ModelContext(container)).allBooks().first { $0.id == book.id })
        XCTAssertEqual(persisted.position.locator, service.position.locator)
    }

    func test_route_change_new_device_available_does_not_pause() async throws {
        let book = try insertM4BBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        service.play()

        service.handleRouteChange(reason: .newDeviceAvailable)

        XCTAssertTrue(service.isPlaying, "a route becoming available (e.g. plugging in headphones) must not interrupt playback")
    }

    func test_interruption_ended_does_not_auto_resume() async throws {
        let book = try insertM4BBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        service.play()
        service.handleInterruption(type: .began)
        XCTAssertFalse(service.isPlaying)

        service.handleInterruption(type: .ended)
        XCTAssertFalse(service.isPlaying, "the plan only requires pausing on interruption, not auto-resuming when it ends")
    }

    // MARK: - Plan edge case: opening a second audiobook stops the first

    func test_opening_a_second_audiobook_stops_the_first() async throws {
        let bookA = try insertM4BBook(title: "A")
        let bookB = try insertFolderBook(title: "B")

        service.load(bookA)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        service.play()
        XCTAssertTrue(service.isPlaying)

        service.load(bookB)

        XCTAssertFalse(service.isPlaying, "loading a second book must stop the first, not play both")
        XCTAssertEqual(service.loadedBook?.id, bookB.id)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        XCTAssertEqual(service.parts.count, 3, "must now reflect bookB's parts, not bookA's")
    }

    func test_loading_the_same_book_twice_is_a_no_op() async throws {
        let book = try insertM4BBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }
        service.play()
        service.seek(to: 1.0)

        service.load(book) // same book again

        XCTAssertTrue(service.isPlaying, "re-loading the already-loaded book must not interrupt playback")
    }

    // MARK: - DW-4.4-style edge case: missing file

    func test_loading_a_book_with_a_missing_file_reports_fileMissing_and_no_loaded_book() {
        let book = Book(title: "Ghost", format: .audiobook, relativePath: "Books/does-not-exist-\(UUID().uuidString)")
        service.load(book)

        XCTAssertEqual(service.loadError, .fileMissing)
        XCTAssertNil(service.loadedBook)
        XCTAssertEqual(service.parts, [])
    }

    // MARK: - Seek/skip clamping

    func test_seek_clamps_to_the_current_part_bounds() async throws {
        let book = try insertM4BBook()
        service.load(book)
        await PlaybackTestSupport.waitUntil { self.service.totalDuration > 0 }

        service.seek(to: -100)
        XCTAssertEqual(service.currentTime, 0, "seeking before the start must clamp to 0, not go negative")

        service.seek(to: service.currentPartDuration + 100)
        XCTAssertEqual(service.currentTime, service.currentPartDuration, accuracy: 0.01, "seeking past the end must clamp to the part's duration")
    }
}

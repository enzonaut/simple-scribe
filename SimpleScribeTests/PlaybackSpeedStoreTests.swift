import XCTest
import SimpleScribeCore
@testable import SimpleScribe

/// DW-5.2: speed persists per book across relaunch. Structurally identical to
/// `ReaderPreferencesTests` (DI'd `UserDefaults` suite; a fresh instance sharing the suite
/// simulates a relaunch) except keyed per-book instead of global.
final class PlaybackSpeedStoreTests: XCTestCase {
    private let suiteName = "PlaybackSpeedStoreTests"
    private var defaults: UserDefaults!
    private var bookA: Book!
    private var bookB: Book!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        bookA = Book(title: "A", format: .audiobook, relativePath: "a.m4b")
        bookB = Book(title: "B", format: .audiobook, relativePath: "b.m4b")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil; bookA = nil; bookB = nil
    }

    func test_default_rate_is_1x() {
        let store = PlaybackSpeedStore(defaults: defaults)
        XCTAssertEqual(store.rate(for: bookA), 1.0)
    }

    func test_DW_5_2_setRate_updates_the_value_for_that_book() {
        let store = PlaybackSpeedStore(defaults: defaults)
        store.setRate(1.5, for: bookA)
        XCTAssertEqual(store.rate(for: bookA), 1.5, accuracy: 0.0001)
    }

    func test_DW_5_2_rate_persists_per_book_independently() {
        let store = PlaybackSpeedStore(defaults: defaults)
        store.setRate(1.5, for: bookA)
        store.setRate(0.75, for: bookB)

        XCTAssertEqual(store.rate(for: bookA), 1.5, accuracy: 0.0001)
        XCTAssertEqual(store.rate(for: bookB), 0.75, accuracy: 0.0001)
    }

    func test_DW_5_2_rate_persists_across_a_fresh_instance() {
        let first = PlaybackSpeedStore(defaults: defaults)
        first.setRate(1.75, for: bookA)

        let relaunched = PlaybackSpeedStore(defaults: defaults)
        XCTAssertEqual(relaunched.rate(for: bookA), 1.75, accuracy: 0.0001)
    }

    func test_rate_clamps_to_range() {
        let store = PlaybackSpeedStore(defaults: defaults)
        store.setRate(10, for: bookA)
        XCTAssertEqual(store.rate(for: bookA), PlaybackSpeedStore.rateRange.upperBound)

        store.setRate(0.01, for: bookA)
        XCTAssertEqual(store.rate(for: bookA), PlaybackSpeedStore.rateRange.lowerBound)
    }

    func test_a_never_configured_suite_falls_back_to_default_not_zero() {
        let store = PlaybackSpeedStore(defaults: defaults)
        XCTAssertEqual(store.rate(for: bookA), 1.0)
    }
}

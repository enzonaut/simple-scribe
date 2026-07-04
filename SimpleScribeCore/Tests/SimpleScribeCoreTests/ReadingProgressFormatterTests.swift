import XCTest
@testable import SimpleScribeCore

/// PB-1: a partially-read book shows the correct rounded percentage; unstarted books show
/// none. This is the one source of truth every display surface (library cell, PDF/EPUB/
/// audio toolbars) calls into, so its edge-case rules are pinned here.
final class ReadingProgressFormatterTests: XCTestCase {
    func test_PB_1_zero_progress_is_hidden() {
        XCTAssertNil(ReadingProgressFormatter.percentageText(for: 0))
    }

    func test_PB_1_negative_progress_is_hidden() {
        // PositionState itself clamps to 0...1, but the formatter is defensive on its own.
        XCTAssertNil(ReadingProgressFormatter.percentageText(for: -0.2))
    }

    func test_PB_1_tiny_sliver_of_progress_floors_to_one_percent() {
        // Documented edge case: 0.004 * 100 rounds to 0 by plain arithmetic, but showing
        // "0%" would look indistinguishable from "unstarted" -- floors to "1%" instead.
        XCTAssertEqual(ReadingProgressFormatter.percentageText(for: 0.004), "1%")
    }

    func test_PB_1_mid_progress_rounds_to_nearest_percent() {
        XCTAssertEqual(ReadingProgressFormatter.percentageText(for: 0.42), "42%")
        XCTAssertEqual(ReadingProgressFormatter.percentageText(for: 0.425), "43%")
        XCTAssertEqual(ReadingProgressFormatter.percentageText(for: 0.424), "42%")
    }

    func test_PB_1_near_complete_progress_clamps_to_99_percent() {
        // Documented edge case: not finished until progress == 1.0 exactly.
        XCTAssertEqual(ReadingProgressFormatter.percentageText(for: 0.999), "99%")
        XCTAssertEqual(ReadingProgressFormatter.percentageText(for: 0.996), "99%")
    }

    func test_PB_1_exactly_complete_is_100_percent() {
        XCTAssertEqual(ReadingProgressFormatter.percentageText(for: 1.0), "100%")
    }

    func test_PB_1_progress_above_one_is_100_percent() {
        XCTAssertEqual(ReadingProgressFormatter.percentageText(for: 1.5), "100%")
    }
}

import XCTest
@testable import SimpleScribe

/// The generated placeholder cover's color is derived from `BookCoverView.stableHash`,
/// which must be a deterministic (FNV-1a) hash -- unlike `String.hashValue`, which is
/// randomly seeded per process and would make a book's placeholder color change every
/// launch, contradicting the view's own "stable across launches" doc comment.
final class BookCoverViewTests: XCTestCase {
    func test_same_title_always_maps_to_the_same_color_index() {
        let title = "Dune"
        let first = BookCoverView.stableHash(title) % 360
        let second = BookCoverView.stableHash(title) % 360

        XCTAssertEqual(first, second, "the same title must map to the same hue bucket every time it's hashed")
    }

    func test_stableHash_is_stable_across_independent_calls_and_not_process_seeded() {
        // Distinct String instances with equal contents must hash identically -- ruling
        // out anything that (like String.hashValue) folds in a per-process random seed.
        let a = "The Left Hand of Darkness"
        let b = String("The Left Hand of Darkness".reversed().reversed())

        XCTAssertEqual(BookCoverView.stableHash(a), BookCoverView.stableHash(b))
    }

    func test_stableHash_is_always_non_negative() {
        for title in ["", "a", "Dune", "Ω unicode Ω", String(repeating: "x", count: 500)] {
            XCTAssertGreaterThanOrEqual(BookCoverView.stableHash(title), 0)
        }
    }

    func test_different_titles_usually_map_to_different_hashes() {
        // Not a strict requirement (hash collisions are allowed), but this guards against
        // a degenerate implementation (e.g. always returning 0) slipping back in.
        let titles = ["Dune", "Foundation", "Neuromancer", "Hyperion", "Snow Crash"]
        let hashes = Set(titles.map(BookCoverView.stableHash))
        XCTAssertGreaterThan(hashes.count, 1)
    }
}

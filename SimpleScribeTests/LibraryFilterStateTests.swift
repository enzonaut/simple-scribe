import XCTest
import SimpleScribeCore
@testable import SimpleScribe

/// DW-3.3 (include/exclude compose, exclusion wins, one-tap clear) and DW-3.4 (search
/// composes with active filters) -- the pure, SwiftUI-free half of the library filter UI.
final class LibraryFilterStateTests: XCTestCase {
    func test_cycle_wraps_none_include_exclude_none() {
        var state = LibraryFilterState()
        let id = UUID()

        XCTAssertEqual(state.state(for: id), .none)
        state.cycle(id)
        XCTAssertEqual(state.state(for: id), .include)
        state.cycle(id)
        XCTAssertEqual(state.state(for: id), .exclude)
        state.cycle(id)
        XCTAssertEqual(state.state(for: id), .none, "a full lap returns to neutral")
    }

    func test_libraryFilter_reflects_include_and_exclude_sets() {
        var state = LibraryFilterState()
        let fiction = UUID()
        let dnf = UUID()
        state.cycle(fiction) // -> include
        state.cycle(dnf) // -> include
        state.cycle(dnf) // -> exclude

        let filter = state.libraryFilter
        XCTAssertEqual(filter.include, [fiction])
        XCTAssertEqual(filter.exclude, [dnf])
    }

    func test_a_collection_that_is_both_included_then_excluded_ends_up_exclude_only() {
        // DW-3.3: "exclusion wins" is enforced by LibraryStore's composition, but the
        // filter *state* itself only ever holds one state per collection at a time
        // (tri-state, not two independent booleans) -- confirming that shape here.
        var state = LibraryFilterState()
        let id = UUID()
        state.cycle(id) // include
        state.cycle(id) // exclude
        XCTAssertEqual(state.libraryFilter.include, [])
        XCTAssertEqual(state.libraryFilter.exclude, [id])
    }

    func test_isActive_true_when_any_filter_or_search_set() {
        var state = LibraryFilterState()
        XCTAssertFalse(state.isActive)

        state.cycle(UUID())
        XCTAssertTrue(state.isActive)

        state.clear()
        XCTAssertFalse(state.isActive)

        state.search = "dune"
        XCTAssertTrue(state.isActive)
    }

    func test_isActive_false_for_whitespace_only_search() {
        var state = LibraryFilterState()
        state.search = "   "
        XCTAssertFalse(state.isActive, "whitespace-only search is not an active filter")
    }

    func test_clear_resets_everything() {
        var state = LibraryFilterState()
        state.cycle(UUID())
        state.cycle(UUID())
        state.search = "dune"

        state.clear()

        XCTAssertTrue(state.perCollection.isEmpty)
        XCTAssertEqual(state.search, "")
        XCTAssertFalse(state.isActive)
    }

    func test_clearCollections_leaves_search_text_alone() {
        var state = LibraryFilterState()
        state.cycle(UUID())
        state.search = "dune"

        state.clearCollections()

        XCTAssertTrue(state.perCollection.isEmpty)
        XCTAssertEqual(state.search, "dune", "clearing collection scope must not discard typed search text")
    }

    func test_remove_drops_a_single_collection_without_affecting_others() {
        var state = LibraryFilterState()
        let a = UUID()
        let b = UUID()
        state.cycle(a)
        state.cycle(b)

        state.remove(a)

        XCTAssertEqual(state.state(for: a), .none)
        XCTAssertEqual(state.state(for: b), .include)
    }

    func test_libraryFilter_forwards_raw_search_string_when_non_blank() {
        var state = LibraryFilterState()
        state.search = "  dune  "
        XCTAssertEqual(state.libraryFilter.search, "  dune  ", "the raw text is forwarded; LibraryStore itself trims/folds for matching")
    }

    func test_libraryFilter_forwards_nil_for_blank_search() {
        var state = LibraryFilterState()
        state.search = "   "
        XCTAssertNil(state.libraryFilter.search, "blank search must not become an active (but meaningless) search filter")
    }
}

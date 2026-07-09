import XCTest
import SimpleScribeCore
@testable import SimpleScribe

/// CF-1..CF-4 (one-tap include toggle, context-menu-only exclude, one-tap chip removal,
/// exclusion-wins/search composition/per-tab scoping unchanged) and DW-3.4 (search composes
/// with active filters) -- the pure, SwiftUI-free half of the library filter UI.
final class LibraryFilterStateTests: XCTestCase {

    // MARK: - CF-1: a plain tap only ever toggles include on/off

    func test_CF_1_toggleInclude_from_none_includes() {
        var state = LibraryFilterState()
        let id = UUID()

        XCTAssertEqual(state.state(for: id), .none)
        state.toggleInclude(id)
        XCTAssertEqual(state.state(for: id), .include)
    }

    func test_CF_1_toggleInclude_from_include_returns_to_neutral() {
        var state = LibraryFilterState()
        let id = UUID()
        state.toggleInclude(id)

        state.toggleInclude(id)

        XCTAssertEqual(state.state(for: id), .none, "tap in, tap out -- no cycling through exclude")
    }

    func test_CF_1_repeated_taps_never_produce_exclude() {
        var state = LibraryFilterState()
        let id = UUID()

        for _ in 0..<10 {
            state.toggleInclude(id)
            XCTAssertNotEqual(state.state(for: id), .exclude, "a plain tap must never land on excluded")
        }
    }

    // MARK: - CF-2: exclusion is a context-menu-only action; a tap on an excluded collection clears it

    func test_CF_2_toggleExclude_from_none_excludes() {
        var state = LibraryFilterState()
        let id = UUID()

        state.toggleExclude(id)

        XCTAssertEqual(state.state(for: id), .exclude)
    }

    func test_CF_2_toggleExclude_again_shows_again_clearing_back_to_neutral() {
        var state = LibraryFilterState()
        let id = UUID()
        state.toggleExclude(id)

        state.toggleExclude(id)

        XCTAssertEqual(state.state(for: id), .none, "'Show Again' on an excluded collection clears it")
    }

    func test_CF_2_toggleExclude_from_include_overrides_to_exclude() {
        var state = LibraryFilterState()
        let id = UUID()
        state.toggleInclude(id) // -> include

        state.toggleExclude(id) // context-menu "Hide these books"

        XCTAssertEqual(state.state(for: id), .exclude)
    }

    func test_CF_2_a_plain_tap_on_an_excluded_collection_clears_it_not_cycles() {
        var state = LibraryFilterState()
        let id = UUID()
        state.toggleExclude(id) // -> exclude, via context menu

        state.toggleInclude(id) // plain tap on the now-excluded row/chip

        XCTAssertEqual(state.state(for: id), .none, "a tap on an excluded collection is a one-tap-back-to-neutral clear, not a step toward include")
    }

    // MARK: - DW-3.3 semantics unchanged: composition, exclusion wins, one-tap clear

    func test_libraryFilter_reflects_include_and_exclude_sets() {
        var state = LibraryFilterState()
        let fiction = UUID()
        let dnf = UUID()
        state.toggleInclude(fiction) // -> include
        state.toggleExclude(dnf) // -> exclude

        let filter = state.libraryFilter
        XCTAssertEqual(filter.include, [fiction])
        XCTAssertEqual(filter.exclude, [dnf])
    }

    func test_a_collection_that_is_both_included_then_excluded_ends_up_exclude_only() {
        // "Exclusion wins" is enforced by LibraryStore's composition, but the filter
        // *state* itself only ever holds one state per collection at a time -- confirming
        // that shape here: including, then hiding via the context menu, leaves it exclude-only.
        var state = LibraryFilterState()
        let id = UUID()
        state.toggleInclude(id) // include
        state.toggleExclude(id) // exclude (overrides the include)
        XCTAssertEqual(state.libraryFilter.include, [])
        XCTAssertEqual(state.libraryFilter.exclude, [id])
    }

    func test_isActive_true_when_any_filter_or_search_set() {
        var state = LibraryFilterState()
        XCTAssertFalse(state.isActive)

        state.toggleInclude(UUID())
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

    // MARK: - CF-3: Clear All still clears everything; a single removal only drops itself

    func test_clear_resets_everything() {
        var state = LibraryFilterState()
        state.toggleInclude(UUID())
        state.toggleExclude(UUID())
        state.search = "dune"

        state.clear()

        XCTAssertTrue(state.perCollection.isEmpty)
        XCTAssertEqual(state.search, "")
        XCTAssertFalse(state.isActive)
    }

    func test_clearCollections_leaves_search_text_alone() {
        var state = LibraryFilterState()
        state.toggleInclude(UUID())
        state.search = "dune"

        state.clearCollections()

        XCTAssertTrue(state.perCollection.isEmpty)
        XCTAssertEqual(state.search, "dune", "clearing collection scope must not discard typed search text")
    }

    func test_CF_3_remove_drops_a_single_included_collection_without_affecting_others() {
        var state = LibraryFilterState()
        let a = UUID()
        let b = UUID()
        state.toggleInclude(a)
        state.toggleInclude(b)

        state.remove(a) // the chip's own "x"

        XCTAssertEqual(state.state(for: a), .none)
        XCTAssertEqual(state.state(for: b), .include, "removing one chip must not affect any other active chip")
    }

    func test_CF_3_remove_drops_a_single_excluded_collection_without_affecting_others() {
        var state = LibraryFilterState()
        let a = UUID()
        let b = UUID()
        state.toggleExclude(a)
        state.toggleInclude(b)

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

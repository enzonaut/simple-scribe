import Foundation
import SimpleScribeCore

/// A single collection's membership in the active filter: `.none` (not filtered),
/// `.include` (only show books in this collection), or `.exclude` (hide books in this
/// collection). There is no ordering/cycling between these cases -- `LibraryFilterState`'s
/// `toggleInclude`/`toggleExclude` below decide which one a gesture lands on, and each
/// only ever transitions to/from `.none` directly, never through the other case. That is
/// the whole point of the interaction rework: a plain tap must never pass through
/// `.exclude` on its way to clearing (CF-1).
enum CollectionFilterState: Equatable {
    case none
    case include
    case exclude
}

/// Pure, SwiftUI/SwiftData-free filter state for the library UI. Kept separate from
/// `LibraryFilter` (the Core query value type) because this is a *UI* concern -- which
/// collections are toggled and what's typed into the search field -- that folds down into
/// a `LibraryFilter` on demand. Being a plain `Equatable` struct makes the
/// toggle/composition/clear logic (CF-1..CF-4, DW-3.3, DW-3.4) directly unit-testable with
/// no view or persistence machinery involved.
struct LibraryFilterState: Equatable {
    private(set) var perCollection: [BookCollection.ID: CollectionFilterState] = [:]
    var search: String = ""

    /// The one gesture a plain tap (sidebar row, active-filter chip) ever calls (CF-1):
    /// neutral -> include, included -> neutral. Tapping an *excluded* collection also
    /// clears it straight back to neutral (CF-2) -- exclusion is never a stop on the way
    /// to somewhere else via a bare tap, only `toggleExclude` below can reach it.
    mutating func toggleInclude(_ id: BookCollection.ID) {
        switch state(for: id) {
        case .none:
            perCollection[id] = .include
        case .include, .exclude:
            perCollection.removeValue(forKey: id)
        }
    }

    /// The explicit secondary action (CF-2), reachable only from a long-press/context
    /// menu ("Hide these books" / "Show again") -- never from a plain tap. Excluded ->
    /// neutral (show again); anything else -> excluded, overriding an active include.
    mutating func toggleExclude(_ id: BookCollection.ID) {
        switch state(for: id) {
        case .exclude:
            perCollection.removeValue(forKey: id)
        case .none, .include:
            perCollection[id] = .exclude
        }
    }

    func state(for id: BookCollection.ID) -> CollectionFilterState {
        perCollection[id] ?? .none
    }

    /// Drops a collection from the filter entirely (used when the collection itself is
    /// deleted, so a stale chip state never silently narrows results for a tag that no
    /// longer exists).
    mutating func remove(_ id: BookCollection.ID) {
        perCollection.removeValue(forKey: id)
    }

    /// Whether any filter or search text is currently narrowing the library -- drives
    /// whether the active-filters bar and "Clear" affordance are shown at all
    /// (recognition over recall, Nielsen #6: don't show controls with nothing to control).
    var isActive: Bool {
        !perCollection.isEmpty || !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// One-tap clear (DW-3.3): resets every chip and the search text.
    mutating func clear() {
        perCollection.removeAll()
        search = ""
    }

    /// Resets only the collection chips ("All Books" in the sidebar), leaving any typed
    /// search text alone -- the user typed that intentionally.
    mutating func clearCollections() {
        perCollection.removeAll()
    }

    /// Folds this UI state into the Core query value type. `LibraryStore` already
    /// implements and tests the include/exclude/search composition (exclusion wins,
    /// diacritic-insensitive search); this is a pure re-shaping, not a reimplementation.
    var libraryFilter: LibraryFilter {
        var include = Set<BookCollection.ID>()
        var exclude = Set<BookCollection.ID>()
        for (id, state) in perCollection {
            switch state {
            case .include: include.insert(id)
            case .exclude: exclude.insert(id)
            case .none: break
            }
        }
        let trimmedSearch = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return LibraryFilter(include: include, exclude: exclude, search: trimmedSearch.isEmpty ? nil : search)
    }
}

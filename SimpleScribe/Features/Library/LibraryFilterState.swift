import Foundation
import SimpleScribeCore

/// A single collection chip's tri-state membership in the active filter. Cycling order
/// is `.none -> .include -> .exclude -> .none`, so one tap always advances to the next
/// state and a full lap returns to neutral -- no separate "clear" gesture needed per chip.
enum CollectionFilterState: Equatable {
    case none
    case include
    case exclude

    func next() -> CollectionFilterState {
        switch self {
        case .none: return .include
        case .include: return .exclude
        case .exclude: return .none
        }
    }
}

/// Pure, SwiftUI/SwiftData-free filter state for the library UI. Kept separate from
/// `LibraryFilter` (the Core query value type) because this is a *UI* concern -- which
/// collections are tri-state toggled and what's typed into the search field -- that folds
/// down into a `LibraryFilter` on demand. Being a plain `Equatable` struct makes the
/// cycling/composition/clear logic (DW-3.3, DW-3.4) directly unit-testable with no view
/// or persistence machinery involved.
struct LibraryFilterState: Equatable {
    private(set) var perCollection: [BookCollection.ID: CollectionFilterState] = [:]
    var search: String = ""

    /// Advances one collection's chip to its next tri-state value. Returning to `.none`
    /// removes the entry entirely, keeping `perCollection` minimal (only non-neutral
    /// collections are ever present).
    mutating func cycle(_ id: BookCollection.ID) {
        let next = state(for: id).next()
        if next == .none {
            perCollection.removeValue(forKey: id)
        } else {
            perCollection[id] = next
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

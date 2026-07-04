import SimpleScribeCore
import SwiftUI

/// The always-visible strip of active include/exclude/search chips (DW-3.3: "active
/// filters stay visible while browsing" -- recognition over recall, Nielsen #6). Only
/// rendered when at least one filter is active, so it never occupies space with nothing
/// to show. Every chip removes only itself with a one-tap "x" (CF-3), alongside a single
/// "Clear All" that resets everything at once.
struct ActiveFiltersBar: View {
    let collections: [BookCollection]
    @Binding var filterState: LibraryFilterState

    private var activeCollections: [BookCollection] {
        collections.filter { filterState.state(for: $0.id) != .none }
    }

    var body: some View {
        if filterState.isActive {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(activeCollections) { collection in
                        chip(for: collection)
                    }
                    if !filterState.search.isEmpty {
                        searchChip
                    }
                    Button("Clear All") { filterState.clear() }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.borderless)
                        .padding(.leading, 4)
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
            }
            .accessibilityIdentifier("ActiveFiltersBar")
        }
    }

    /// CF-3: the chip's only action is its own "x" -- removing just this one collection's
    /// filter, leaving every other chip (and search) untouched. Include/exclude stay
    /// distinct by color *and* shape (blue check vs. red nosign), unchanged from before.
    private func chip(for collection: BookCollection) -> some View {
        let isExcluding = filterState.state(for: collection.id) == .exclude
        return HStack(spacing: 4) {
            Label(collection.name, systemImage: isExcluding ? "nosign" : "checkmark.circle.fill")
                .font(.footnote.weight(.medium))
            Button {
                filterState.remove(collection.id)
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(collection.name) filter")
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isExcluding ? Color.red : Color.accentColor, in: Capsule())
    }

    private var searchChip: some View {
        HStack(spacing: 4) {
            Label("\u{201C}\(filterState.search)\u{201D}", systemImage: "magnifyingglass")
                .font(.footnote.weight(.medium))
            Button {
                filterState.search = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clear search")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.thinMaterial, in: Capsule())
    }
}

import SimpleScribeCore
import SwiftUI

/// The always-visible strip of active include/exclude chips (DW-3.3: "active filters
/// stay visible while browsing" -- recognition over recall, Nielsen #6). Only rendered
/// when at least one filter is active, so it never occupies space with nothing to show.
/// Each chip is independently removable (tap the chip) alongside a single "Clear All".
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

    private func chip(for collection: BookCollection) -> some View {
        let isExcluding = filterState.state(for: collection.id) == .exclude
        return Button {
            filterState.cycle(collection.id) // tap again to advance/clear this one chip
        } label: {
            Label(collection.name, systemImage: isExcluding ? "nosign" : "checkmark.circle.fill")
                .font(.footnote.weight(.medium))
        }
        .buttonStyle(.borderedProminent)
        .tint(isExcluding ? .red : .accentColor)
    }

    private var searchChip: some View {
        Label("\u{201C}\(filterState.search)\u{201D}", systemImage: "magnifyingglass")
            .font(.footnote.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.thinMaterial, in: Capsule())
    }
}

import SwiftUI

/// The two empty states the plan calls out explicitly (DW-3.5): first-run (nothing has
/// ever been imported) and zero-match (filters/search hide everything). Distinct copy and
/// action per Norman's signifiers -- each tells the user exactly what happened and gives
/// exactly one way out, rather than a single generic "nothing here."
///
/// `tab` makes the first-run copy format-aware (PB-3: "No audiobooks yet" vs. a PDF/EPUB
/// prompt on the Books tab) -- see `LibraryTab.emptyLibraryMessage`.
struct EmptyStateView: View {
    enum Kind {
        case firstRun
        case zeroMatch
    }

    let kind: Kind
    let tab: LibraryTab
    var onImport: () -> Void = {}
    var onClearFilters: () -> Void = {}

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: symbolName)
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.title3.bold())
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            actionButton
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier(kind == .firstRun ? "FirstRunEmptyState" : "ZeroMatchEmptyState")
    }

    private var symbolName: String {
        switch kind {
        case .firstRun: return tab.systemImage
        case .zeroMatch: return "magnifyingglass"
        }
    }

    private var title: String {
        switch kind {
        case .firstRun: return tab == .audio ? "No audiobooks yet" : "No books yet"
        case .zeroMatch: return "No matches"
        }
    }

    private var message: String {
        switch kind {
        case .firstRun:
            return tab.emptyLibraryMessage
        case .zeroMatch:
            return "No \(tab == .audio ? "audiobooks" : "books") match your current filters and search."
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch kind {
        case .firstRun:
            Button(tab == .audio ? "Import an Audiobook" : "Import a Book", action: onImport)
                .buttonStyle(.borderedProminent)
        case .zeroMatch:
            Button("Clear Filters", action: onClearFilters)
                .buttonStyle(.bordered)
        }
    }
}

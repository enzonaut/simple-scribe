import SwiftUI

/// The two empty states the plan calls out explicitly (DW-3.5): first-run (nothing has
/// ever been imported) and zero-match (filters/search hide everything). Distinct copy and
/// action per Norman's signifiers -- each tells the user exactly what happened and gives
/// exactly one way out, rather than a single generic "nothing here."
struct EmptyStateView: View {
    enum Kind {
        case firstRun
        case zeroMatch
    }

    let kind: Kind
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
        case .firstRun: return "books.vertical"
        case .zeroMatch: return "magnifyingglass"
        }
    }

    private var title: String {
        switch kind {
        case .firstRun: return "Your library is empty"
        case .zeroMatch: return "No matches"
        }
    }

    private var message: String {
        switch kind {
        case .firstRun:
            return "Import a PDF, EPUB, or audiobook from Files to get started."
        case .zeroMatch:
            return "No books match your current filters and search."
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch kind {
        case .firstRun:
            Button("Import a Book", action: onImport)
                .buttonStyle(.borderedProminent)
        case .zeroMatch:
            Button("Clear Filters", action: onClearFilters)
                .buttonStyle(.bordered)
        }
    }
}

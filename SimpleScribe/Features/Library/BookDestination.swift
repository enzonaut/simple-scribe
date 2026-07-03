import SimpleScribeCore
import SwiftUI

/// The pure, unit-testable half of the navigation seam the plan pins for this phase:
/// which kind of destination a book routes to, independent of any view. Phases 4-5 read
/// this exact mapping when they replace `ReaderPlaceholderView` with the real reader/
/// player screens -- the mapping itself never changes.
enum BookDestinationKind: Equatable {
    case pdf
    case epub
    case audiobook
}

/// Navigation seam: `BookDestination.view(for:store:)` routes on `book.format`. Phase 4
/// swaps the `.pdf`/`.epub` cases for the real reader screens (they need `store` to persist
/// position -- see `LibraryStore.updatePosition`); `.audiobook` stays a placeholder until
/// Phase 5. Call sites (`NavigationLink(value: book)` + `.navigationDestination(for:
/// Book.self)` in `BookGridView`) never change.
enum BookDestination {
    static func kind(for book: Book) -> BookDestinationKind {
        switch book.format {
        case .pdf: return .pdf
        case .epub: return .epub
        case .audiobook: return .audiobook
        }
    }

    @ViewBuilder
    static func view(for book: Book, store: LibraryStore) -> some View {
        switch kind(for: book) {
        case .pdf:
            PDFReaderView(book: book, store: store)
        case .epub:
            EPUBReaderView(book: book, store: store)
        case .audiobook:
            ReaderPlaceholderView(book: book, kind: .audiobook)
        }
    }
}

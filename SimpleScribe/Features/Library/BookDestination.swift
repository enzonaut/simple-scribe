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

/// Navigation seam: `BookDestination.view(for:)` routes on `book.format`. Every case
/// currently renders a placeholder (this phase's explicit OUT-of-scope note); Phases 4-5
/// swap only the bodies of the `switch`, never the call sites (`NavigationLink(value:
/// book)` + `.navigationDestination(for: Book.self)` in `BookGridView`).
enum BookDestination {
    static func kind(for book: Book) -> BookDestinationKind {
        switch book.format {
        case .pdf: return .pdf
        case .epub: return .epub
        case .audiobook: return .audiobook
        }
    }

    @ViewBuilder
    static func view(for book: Book) -> some View {
        switch kind(for: book) {
        case .pdf:
            ReaderPlaceholderView(book: book, kind: .pdf)
        case .epub:
            ReaderPlaceholderView(book: book, kind: .epub)
        case .audiobook:
            ReaderPlaceholderView(book: book, kind: .audiobook)
        }
    }
}

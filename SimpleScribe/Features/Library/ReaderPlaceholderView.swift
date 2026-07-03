import SimpleScribeCore
import SwiftUI

/// Placeholder destination for every `BookDestinationKind` until Phases 4 (PDF/EPUB) and
/// 5 (audio) replace it with the real reader/player screens. Explicitly OUT of this
/// phase's scope -- its only job is to prove the navigation seam routes correctly and
/// give the user *something* rather than a dead tap target.
struct ReaderPlaceholderView: View {
    let book: Book
    let kind: BookDestinationKind

    private var symbolName: String {
        switch kind {
        case .pdf: return "doc.richtext"
        case .epub: return "book"
        case .audiobook: return "headphones"
        }
    }

    private var comingSoonText: String {
        switch kind {
        case .pdf, .epub: return "The reader arrives in a later phase."
        case .audiobook: return "The player arrives in a later phase."
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbolName)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(book.title)
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            Text(comingSoonText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

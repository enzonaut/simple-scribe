import SimpleScribeCore
import SwiftUI

/// The two root tabs (PB-3): "Books" (PDF + EPUB) and "Audio" (audiobooks). This is the
/// single place a book's format maps to which tab it belongs in -- `LibraryViewModel`,
/// `BookGridView`, `CollectionSidebarView`, and `EmptyStateView` all read `formats`/`title`/
/// `systemImage` from here rather than repeating the pdf/epub-vs-audiobook split.
enum LibraryTab: CaseIterable, Identifiable, Hashable {
    case books
    case audio

    var id: Self { self }

    /// The `BookFormat`s this tab's `LibraryFilter.formats` scope is fixed to.
    var formats: Set<BookFormat> {
        switch self {
        case .books: return [.pdf, .epub]
        case .audio: return [.audiobook]
        }
    }

    var title: String {
        switch self {
        case .books: return "Books"
        case .audio: return "Audio"
        }
    }

    var systemImage: String {
        switch self {
        case .books: return "book"
        case .audio: return "headphones"
        }
    }

    /// PB-4: the tab an imported book lands in, purely a function of its format -- used to
    /// build the "went to the other tab" import hint.
    static func containing(_ format: BookFormat) -> LibraryTab {
        allCases.first { $0.formats.contains(format) } ?? .books
    }

    var searchPrompt: String {
        switch self {
        case .books: return "Search books by title or author"
        case .audio: return "Search audiobooks by title or author"
        }
    }

    /// First-run empty-state copy (DW-3.5 lineage, now format-aware per tab).
    var emptyLibraryMessage: String {
        switch self {
        case .books: return "Import a PDF or EPUB from Files to get started."
        case .audio: return "Import an audiobook (m4b, m4a, or a folder of mp3s) from Files to get started."
        }
    }
}

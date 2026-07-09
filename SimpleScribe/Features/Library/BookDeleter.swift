import Foundation
import SimpleScribeCore

/// Combines the two halves of "delete a book" that necessarily live in different places:
/// the SwiftData record (`LibraryStore`, Core) and the on-disk container copy
/// (`ContainerFileStore`, app-target-only -- Core must stay ignorant of the `Books/
/// <hash>/...` convention, DW-1.4). This is the pure orchestration the phase brief calls
/// out for unit testing (DW-3.6).
///
/// Order matters: the record is deleted (and saved) *first*. If that throws, nothing else
/// happens and the book is untouched -- a safe failure. If it succeeds, the book is
/// already gone from every future query, so file removal afterward is best-effort (same
/// `try?`-style tolerance `ContainerFileStore` already uses elsewhere): a failed removal
/// only orphans bytes on disk, never leaves a `Book` pointing at files that don't exist.
enum BookDeleter {
    @MainActor
    static func delete(_ book: Book, from store: LibraryStore) throws {
        let relativePath = book.relativePath
        try store.deleteBook(book)
        ContainerFileStore.removeCopy(relativePath: relativePath)
    }
}

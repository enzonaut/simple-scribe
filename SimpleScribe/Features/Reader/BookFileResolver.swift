import Foundation
import SimpleScribeCore

/// Resolves a `Book.relativePath` (Phase 1 constraint: always relative to the app
/// container, never absolute) to the real file the reader screens need to open. This is
/// the one place that convention is decoded on the read side, mirroring how
/// `ContainerFileStore` is the one place it is encoded on the write side.
enum BookFileResolver {
    /// The absolute URL `book`'s content currently lives at, whether or not anything is
    /// actually there -- callers check `exists(_:)` first.
    static func url(for book: Book) -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent(book.relativePath)
    }

    /// True when `book`'s file (or, for a folder-of-parts audiobook, its directory) is
    /// actually present on disk right now.
    static func exists(_ book: Book) -> Bool {
        FileManager.default.fileExists(atPath: url(for: book).path)
    }
}

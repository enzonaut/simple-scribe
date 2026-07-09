import Foundation
import SimpleScribeCore
import SwiftData

/// Background persistence for the importer, isolated from `LibraryStore`'s `@MainActor`
/// context. SwiftData supports multiple independent `ModelContext`s over one
/// `ModelContainer`; `@ModelActor` is the documented shape for background writes (bulk
/// import here), the same way `LibraryStore` is the UI-facing shape for reads/CRUD. Both
/// contexts persist to, and eventually observe, the same underlying store -- this keeps
/// the entire import pipeline off the main actor (the phase's explicit constraint)
/// without hopping to `LibraryStore` for every write.
@ModelActor
actor ImportPersistence {
    /// The first `Book` whose `relativePath` starts with `prefix` -- duplicate detection
    /// keyed off the content hash embedded in the relative path a copy was given.
    func existingBook(relativePathPrefix prefix: String) throws -> Book? {
        try modelContext.fetch(FetchDescriptor<Book>()).first { $0.relativePath.hasPrefix(prefix) }
    }

    /// Inserts and durably saves a newly-imported `Book`.
    func insert(_ book: Book) throws {
        modelContext.insert(book)
        try modelContext.save()
    }
}

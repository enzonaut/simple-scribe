import Foundation
import SwiftData

/// The library use-case boundary: answers filtered/searched queries and owns collection
/// lifecycle and tag/untag. A deep module — callers hand it a `LibraryFilter` value and get
/// books back; all normalization, set logic, exclusion precedence, and persistence are hidden.
///
/// Filtering is done in memory over the fetched books. At personal-library scale this is
/// negligible and lets the set semantics (union include, exclusion-wins) and diacritic-
/// insensitive search be expressed exactly — things SwiftData predicates express poorly.
@MainActor
public final class LibraryStore {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public convenience init(container: ModelContainer) {
        self.init(context: ModelContext(container))
    }

    // MARK: - Query

    /// All books matching `filter`, sorted newest-first (`addedAt` descending).
    public func books(filter: LibraryFilter = .all) -> [Book] {
        let all = allBooks()
        let needle = Self.normalizedSearch(filter.search)

        return all.filter { book in
            passesInclude(book, include: filter.include)
                && passesExclude(book, exclude: filter.exclude)
                && matchesSearch(book, needle: needle)
                && passesFormat(book, formats: filter.formats)
        }
    }

    /// Every book, newest-first. Unfiltered convenience.
    public func allBooks() -> [Book] {
        let descriptor = FetchDescriptor<Book>(
            sortBy: [SortDescriptor(\.addedAt, order: .reverse)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Every collection, alphabetized by name (case-insensitive).
    public func allCollections() -> [BookCollection] {
        let descriptor = FetchDescriptor<BookCollection>()
        let all = (try? context.fetch(descriptor)) ?? []
        return all.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: - Collection lifecycle

    /// Creates a collection. Names are unique case-insensitively; blank names are rejected.
    @discardableResult
    public func createCollection(name: String) throws -> BookCollection {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw LibraryError.emptyCollectionName }
        guard !collectionExists(named: trimmed) else {
            throw LibraryError.duplicateCollectionName(trimmed)
        }
        let collection = BookCollection(name: trimmed)
        context.insert(collection)
        try context.save()
        return collection
    }

    /// Renames a collection, enforcing the same uniqueness/blank rules. A no-op rename
    /// (same name) is allowed.
    public func renameCollection(_ collection: BookCollection, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw LibraryError.emptyCollectionName }
        if trimmed.localizedCaseInsensitiveCompare(collection.name) != .orderedSame,
           collectionExists(named: trimmed) {
            throw LibraryError.duplicateCollectionName(trimmed)
        }
        collection.name = trimmed
        try context.save()
    }

    /// Deletes a collection. Its books are kept — only the tag and its associations go
    /// away (nullify delete rule). DW-1.3.
    public func deleteCollection(_ collection: BookCollection) throws {
        context.delete(collection)
        try context.save()
    }

    // MARK: - Book deletion

    /// Deletes `book`'s record (and its collection memberships) from the store. Callers
    /// that also need to remove the book's on-disk files (the `Books/<hash>/...`
    /// container copy) do so separately -- the Core package deliberately knows nothing
    /// about that container convention (DW-1.4: no engine/infra knowledge here). See the
    /// app target's `BookDeleter` for the combined record+files operation (DW-3.6).
    public func deleteBook(_ book: Book) throws {
        context.delete(book)
        try context.save()
    }

    // MARK: - Position (Phase 4)

    /// Persists `book`'s reading/listening position. Reader screens call this frequently
    /// (debounced) as the user reads; the position itself stays engine-opaque (DW-1.4) --
    /// this method carries no PDFKit/Readium/AVFoundation knowledge, only an assignment
    /// and a save.
    public func updatePosition(_ position: PositionState, for book: Book) throws {
        book.position = position
        try context.save()
    }

    // MARK: - Tag / untag

    /// Adds `book` to `collection` if not already a member (idempotent).
    public func addBook(_ book: Book, to collection: BookCollection) throws {
        guard !book.collections.contains(where: { $0.id == collection.id }) else { return }
        book.collections.append(collection)
        try context.save()
    }

    /// Removes `book` from `collection` if present (idempotent). The book is untouched
    /// otherwise.
    public func removeBook(_ book: Book, from collection: BookCollection) throws {
        book.collections.removeAll { $0.id == collection.id }
        try context.save()
    }

    // MARK: - Filter stages

    private func passesInclude(_ book: Book, include: Set<UUID>) -> Bool {
        guard !include.isEmpty else { return true } // empty include = all
        return book.collections.contains { include.contains($0.id) }
    }

    private func passesExclude(_ book: Book, exclude: Set<UUID>) -> Bool {
        guard !exclude.isEmpty else { return true }
        // Book is dropped if it belongs to any excluded collection (exclusion wins).
        return !book.collections.contains { exclude.contains($0.id) }
    }

    /// PB-3: the Books/Audio tab scope. Empty `formats` (the default `LibraryFilter()`)
    /// matches every format, same "empty means no restriction" convention as `include`.
    private func passesFormat(_ book: Book, formats: Set<BookFormat>) -> Bool {
        guard !formats.isEmpty else { return true }
        return formats.contains(book.format)
    }

    private func matchesSearch(_ book: Book, needle: String?) -> Bool {
        guard let needle else { return true }
        if Self.fold(book.title).contains(needle) { return true }
        if let author = book.author, Self.fold(author).contains(needle) { return true }
        return false
    }

    // MARK: - Helpers

    private func collectionExists(named name: String) -> Bool {
        allCollections().contains {
            $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
        }
    }

    /// Normalizes a raw search string to a folded needle, or nil when there is nothing to
    /// search for (blank/whitespace-only input applies no filter).
    private static func normalizedSearch(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return fold(trimmed)
    }

    /// Case- and diacritic-insensitive folding for substring comparison.
    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}

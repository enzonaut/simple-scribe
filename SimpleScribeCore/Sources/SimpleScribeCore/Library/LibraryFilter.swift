import Foundation

/// A query against the library. A pure value type — it deliberately does **not** reference
/// the SwiftData models, so a use case can describe "what to show" without depending on the
/// persistence entity (Clean Architecture: use-case input decoupled from the entity).
///
/// The id sets hold `BookCollection.ID` values (`== UUID`), matching the plan's
/// `Set<Collection.ID>` contract.
///
/// Semantics (see `LibraryStore.books(filter:)`):
/// - `include` empty  -> every book passes the include stage.
/// - `include` non-empty -> a book passes if it is in **at least one** included collection (union).
/// - `exclude` -> a book is removed if it is in **any** excluded collection.
/// - Exclusion is applied after inclusion, so a book in both is excluded ("exclusion wins").
/// - `search` nil/blank -> no search filter; otherwise a case- and diacritic-insensitive
///   substring match over title OR author.
/// - All stages compose with AND.
public struct LibraryFilter: Sendable, Equatable {
    public var include: Set<UUID>
    public var exclude: Set<UUID>
    public var search: String?

    public init(
        include: Set<UUID> = [],
        exclude: Set<UUID> = [],
        search: String? = nil
    ) {
        self.include = include
        self.exclude = exclude
        self.search = search
    }

    /// The empty filter — matches the whole library.
    public static let all = LibraryFilter()
}

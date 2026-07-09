import Foundation
import SwiftData

/// A tag-style collection. A book can belong to many collections and a collection holds
/// many books (many-to-many). Named `BookCollection` rather than `Collection` to avoid
/// shadowing the `Swift.Collection` protocol; `BookCollection.ID == UUID`, so it satisfies
/// the plan's `Set<Collection.ID>` filter contract.
///
/// The inverse relationship is declared here; its delete rule is the default **nullify**,
/// so deleting a collection removes the association from each book but never deletes the
/// book itself (DW-1.3).
@Model
public final class BookCollection {
    @Attribute(.unique) public var id: UUID
    @Attribute(.unique) public var name: String

    @Relationship(inverse: \Book.collections)
    public var books: [Book]

    public init(id: UUID = UUID(), name: String, books: [Book] = []) {
        self.id = id
        self.name = name
        self.books = books
    }
}

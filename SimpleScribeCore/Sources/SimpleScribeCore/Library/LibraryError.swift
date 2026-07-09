import Foundation

/// Failures surfaced by `LibraryStore` write operations. Kept small and specific so
/// callers can react (e.g. show "name already used") without inspecting SwiftData internals.
public enum LibraryError: Error, Equatable {
    /// A collection with this (case-insensitive) name already exists.
    case duplicateCollectionName(String)
    /// A blank collection name was supplied.
    case emptyCollectionName
}

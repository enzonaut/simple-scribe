import Foundation
import SwiftData

/// A single library item — a PDF, an EPUB, or an audiobook.
///
/// Files live inside the app container; `relativePath` is stored **relative** to that
/// container root because the absolute container path changes across reinstalls
/// (a Phase 1 constraint). Callers resolve it against the current container at use time.
@Model
public final class Book {
    /// Stable identity independent of SwiftData's `PersistentIdentifier`, so `Book.ID`
    /// is a plain `UUID` that is safe to pass across contexts and store in filters.
    @Attribute(.unique) public var id: UUID

    public var title: String
    public var author: String?

    /// String-backed on the model so SwiftData stores a stable raw value.
    public var formatRaw: String

    /// Path relative to the app container root. Never an absolute path.
    public var relativePath: String

    @Attribute(.externalStorage) public var coverData: Data?

    public var addedAt: Date

    // Engine-opaque position, flattened to stored columns; exposed via `position`.
    public var positionLocator: String
    public var positionProgress: Double

    /// Tag-style membership. Many-to-many with `BookCollection`.
    /// Default nullify delete behavior: deleting a collection detaches it here but
    /// never deletes the book (DW-1.3).
    public var collections: [BookCollection]

    public init(
        id: UUID = UUID(),
        title: String,
        author: String? = nil,
        format: BookFormat,
        relativePath: String,
        coverData: Data? = nil,
        addedAt: Date = Date(),
        position: PositionState = .start,
        collections: [BookCollection] = []
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.formatRaw = format.rawValue
        self.relativePath = relativePath
        self.coverData = coverData
        self.addedAt = addedAt
        self.positionLocator = position.locator
        self.positionProgress = position.progress
        self.collections = collections
    }

    /// Typed accessor over `formatRaw`. Unknown raw values (from a future schema)
    /// fall back to `.pdf` rather than crashing.
    public var format: BookFormat {
        get { BookFormat(rawValue: formatRaw) ?? .pdf }
        set { formatRaw = newValue.rawValue }
    }

    /// Engine-opaque reading position as a value type.
    public var position: PositionState {
        get { PositionState(locator: positionLocator, progress: positionProgress) }
        set {
            positionLocator = newValue.locator
            positionProgress = newValue.progress
        }
    }
}

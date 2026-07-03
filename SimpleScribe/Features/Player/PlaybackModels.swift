import Foundation

/// One chapter within a single-file audiobook's timeline (m4b chapter metadata, or the
/// single-chapter fallback when a file has none). Chapters are a property of *one* asset's
/// internal timeline -- they never span multiple parts, which is why a multi-part
/// folder-of-mp3s book has no chapters at all (`PlaybackService.chapters == []`); its
/// navigation unit is `PlaybackPart` instead.
struct PlaybackChapter: Identifiable, Equatable, Sendable {
    let id: Int
    let title: String
    let start: TimeInterval
    let duration: TimeInterval
}

/// One playable file within a book: the whole file for a single-file audiobook (exactly
/// one part), or one track for a folder-of-mp3s audiobook (many parts, already ordered by
/// `ContainerFileStore`'s `NNNN-` filename prefix -- see `PartListBuilder`).
struct PlaybackPart: Identifiable, Equatable, Sendable {
    let id: Int
    let title: String
    let url: URL
}

/// A book position expressed the way audio playback naturally tracks it: which part is
/// playing, and how far into that part. `PlaybackLocatorCoding` converts this to and from
/// the plain `String` `Book.position.locator` stores, keeping `SimpleScribeCore` engine-
/// opaque (DW-1.4) -- the same role `EPUBLocatorCoding` plays for the EPUB engine.
struct PlaybackLocator: Equatable {
    let partIndex: Int
    let offset: TimeInterval
}

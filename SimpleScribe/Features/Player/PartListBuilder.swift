import Foundation
import SimpleScribeCore

/// Turns a `Book`'s resolved container file into its ordered playable parts. A single-file
/// audiobook (m4b/m4a) has exactly one part; a folder-of-mp3s audiobook has one part per
/// file, already in play order because `ContainerFileStore.copyFolder` baked the resolved
/// order into each copy's `NNNN-<original filename>` prefix at import time (Phase 2) -- a
/// plain sorted directory listing reproduces it with no metadata re-read needed.
enum PartListBuilder {
    static func parts(for book: Book) -> [PlaybackPart] {
        let url = BookFileResolver.url(for: book)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            return []
        }
        guard isDirectory.boolValue else {
            return [PlaybackPart(id: 0, title: book.title, url: url)]
        }

        let entries = ((try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        )) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }

        return entries.enumerated().map { index, fileURL in
            PlaybackPart(id: index, title: displayTitle(for: fileURL), url: fileURL)
        }
    }

    /// Strips the `NNNN-` order prefix `ContainerFileStore` bakes into folder parts and the
    /// file extension, so the part picker shows something readable instead of
    /// `"0002-b-second-on-disk.mp3"`.
    private static func displayTitle(for url: URL) -> String {
        var name = url.deletingPathExtension().lastPathComponent
        if let dashIndex = name.firstIndex(of: "-"),
           Int(name[name.startIndex..<dashIndex]) != nil {
            name = String(name[name.index(after: dashIndex)...])
        }
        return name.isEmpty ? url.lastPathComponent : name
    }
}

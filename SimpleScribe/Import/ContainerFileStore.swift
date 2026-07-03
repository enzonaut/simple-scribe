import CryptoKit
import Foundation

/// Copies validated source files into the app container and names the copy after a
/// content hash, so duplicate detection needs no schema change to `Book` -- "does a book
/// with this hash already exist" is exactly "does any book's relativePath start with
/// `Books/<hash>/`". All paths returned are relative to the app container root (Phase 1
/// constraint: absolute container paths change across reinstalls).
enum ContainerFileStore {
    private static let chunkSize = 1 << 20 // 1 MiB, so hashing a feature-length audiobook doesn't load it whole into memory.

    static func booksRootDirectory() throws -> URL {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw ImportError.ioFailure(reason: "no Documents directory")
        }
        let root = documents.appendingPathComponent("Books", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    /// SHA-256 hex digest of a single file's contents.
    static func hash(of url: URL) throws -> String {
        var hasher = SHA256()
        try feed(&hasher, from: url)
        return hasher.finalize().hexString
    }

    /// SHA-256 over the concatenation of several files' contents, in the given order --
    /// gives a folder-of-mp3s book one stable identity for duplicate detection.
    static func hash(ofOrderedFiles urls: [URL]) throws -> String {
        var hasher = SHA256()
        for url in urls {
            try feed(&hasher, from: url)
        }
        return hasher.finalize().hexString
    }

    /// The relative-path prefix a book with this content hash would live under. Checked
    /// against existing books *before* any copy happens, so a duplicate import touches
    /// neither the filesystem nor SwiftData.
    ///
    /// Deliberately has no trailing slash: a single-file book's path is
    /// `Books/<hash>/<filename>` but a folder book's path is `Books/<hash>` (no
    /// filename component), so only the un-slashed prefix matches both. This stays safe
    /// against cross-hash collisions because two different hashes are two different
    /// fixed-length hex strings -- one is never a literal prefix of the other.
    static func relativePathPrefix(hash: String) -> String {
        "Books/\(hash)"
    }

    /// Copies a single source file into `Books/<hash>/<original filename>`. On any
    /// failure the partial destination directory is removed before rethrowing -- no
    /// orphan copy survives a failed import (DW-2.2).
    ///
    /// The caller has already checked (via the dedupe lookup) that no `Book` references
    /// this hash, so any directory already at this path is an orphan of identical content
    /// (same hash) -- e.g. left behind by a deleted book or an interrupted prior run --
    /// and is safely replaced rather than treated as a copy failure.
    static func copySingleFile(from sourceURL: URL, hash: String) throws -> String {
        let destinationDir = try booksRootDirectory().appendingPathComponent(hash, isDirectory: true)
        try? FileManager.default.removeItem(at: destinationDir)
        do {
            try FileManager.default.createDirectory(at: destinationDir, withIntermediateDirectories: true)
            let destination = destinationDir.appendingPathComponent(sourceURL.lastPathComponent)
            try FileManager.default.copyItem(at: sourceURL, to: destination)
            return "Books/\(hash)/\(sourceURL.lastPathComponent)"
        } catch {
            try? FileManager.default.removeItem(at: destinationDir)
            throw ImportError.ioFailure(reason: "couldn't copy file into the library")
        }
    }

    /// Copies an ordered set of folder parts into `Books/<hash>/NNNN-<original filename>`,
    /// baking the resolved play order into the filenames so a later plain directory
    /// listing (Phase 5) reproduces it without re-reading metadata. Returns the folder's
    /// relative path. On any failure the whole destination directory is removed.
    static func copyFolder(orderedFiles: [URL], hash: String) throws -> String {
        let destinationDir = try booksRootDirectory().appendingPathComponent(hash, isDirectory: true)
        try? FileManager.default.removeItem(at: destinationDir) // see copySingleFile: safe, same-hash orphan.
        do {
            try FileManager.default.createDirectory(at: destinationDir, withIntermediateDirectories: true)
            for (index, source) in orderedFiles.enumerated() {
                let prefixed = String(format: "%04d-%@", index, source.lastPathComponent)
                try FileManager.default.copyItem(at: source, to: destinationDir.appendingPathComponent(prefixed))
            }
            return "Books/\(hash)"
        } catch {
            try? FileManager.default.removeItem(at: destinationDir)
            throw ImportError.ioFailure(reason: "couldn't copy folder into the library")
        }
    }

    /// Removes a previously-copied file/folder, given the relative path `copySingleFile`
    /// or `copyFolder` returned. Used to roll back a copy when a later step (metadata
    /// extraction, persistence) fails after the copy already succeeded.
    static func removeCopy(relativePath: String) {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let components = relativePath.split(separator: "/")
        guard components.count >= 2, components[0] == "Books" else { return }
        let hashDir = documents.appendingPathComponent("Books").appendingPathComponent(String(components[1]))
        try? FileManager.default.removeItem(at: hashDir)
    }

    private static func feed(_ hasher: inout SHA256, from url: URL) throws {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            throw ImportError.ioFailure(reason: "could not read \(url.lastPathComponent)")
        }
        defer { try? handle.close() }
        while let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
    }
}

private extension Digest {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}

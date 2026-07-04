import Foundation
import os
import SimpleScribeCore
import SwiftData

/// One file's outcome from a batch import: either it produced a `Book` (freshly created,
/// or the existing one if it was already imported) or it failed with a reason.
///
/// Pinned by the plan as the importer's cross-phase seam -- Phase 3's import button
/// depends on this exact shape.
struct ImportReport {
    let imported: [Book]
    let failures: [(URL, ImportError)]
    /// Distinguishes one report instance from the next (e.g. for `.task(id:)` in
    /// `ImportStatusBanner`), independent of `imported`/`failures` content -- two
    /// otherwise-identical imports (down to importing the exact same already-imported
    /// file twice) still get distinct reports so a repeated "Imported 1 book" restarts
    /// its own auto-dismiss timer instead of piggybacking on the (already-fired) old one.
    let id = UUID()

    /// A report is safe to auto-dismiss only when nothing failed: a failure reason must
    /// stay on screen until the user reads and dismisses it, never disappear on its own
    /// (DW-3.5 discipline -- failures are never swallowed).
    var isSuccessOnly: Bool { failures.isEmpty }
}

/// The import barricade: validates, copies into the app container, extracts metadata,
/// and creates `Book` records. Everything downstream of a `Book` returned here can assume
/// it is valid -- the barricade constraint the plan calls for.
///
/// Fully off the main actor: sniffing, hashing, copying, and PDFKit/Readium/AVFoundation
/// parsing all run on this class's own (non-actor) execution context, and persistence
/// happens on `ImportPersistence`, a background `@ModelActor`. No step here ever touches
/// `@MainActor` state.
final class BookImporter {
    private static let log = Logger(subsystem: "com.simplescribe.app", category: "import")

    private let persistence: ImportPersistence

    init(modelContainer: ModelContainer) {
        persistence = ImportPersistence(modelContainer: modelContainer)
    }

    /// Imports every URL independently: one file's failure never aborts the batch, and
    /// never leaves a partial copy or a half-created `Book` behind (rollback contract).
    func importFiles(_ urls: [URL]) async -> ImportReport {
        var imported: [Book] = []
        var failures: [(URL, ImportError)] = []

        for url in urls {
            do {
                imported.append(try await importOne(url))
            } catch let error as ImportError {
                Self.logDetailedReason(error, for: url)
                failures.append((url, error))
            } catch {
                let wrapped = ImportError.ioFailure(reason: error.localizedDescription)
                Self.logDetailedReason(wrapped, for: url)
                failures.append((url, wrapped))
            }
        }
        return ImportReport(imported: imported, failures: failures)
    }

    private func importOne(_ url: URL) async throws -> Book {
        let accessedScope = url.startAccessingSecurityScopedResource()
        defer { if accessedScope { url.stopAccessingSecurityScopedResource() } }

        switch try FileKindSniffer.sniff(url) {
        case .pdf:
            return try await importSingleFile(url, format: .pdf) { try PDFMetadataExtractor.extract(from: $0) }
        case .epub:
            return try await importSingleFile(url, format: .epub) { try await EPUBMetadataExtractor.extract(from: $0) }
        case .audioFile:
            return try await importSingleFile(url, format: .audiobook) { try await AudioMetadataExtractor.extract(from: $0) }
        case .audioFolder:
            return try await importFolder(url)
        }
    }

    /// Shared path for every single-file format: hash -> dedupe -> copy -> extract ->
    /// insert, with the copy rolled back if extraction or persistence fails afterward.
    private func importSingleFile(
        _ url: URL,
        format: BookFormat,
        extract: (URL) async throws -> ImportedMetadata
    ) async throws -> Book {
        let hash = try ContainerFileStore.hash(of: url)
        let prefix = ContainerFileStore.relativePathPrefix(hash: hash)
        if let existing = try await persistence.existingBook(relativePathPrefix: prefix) {
            return existing // re-import of an identical file: no duplicate Book (DW-2.3)
        }

        let relativePath = try ContainerFileStore.copySingleFile(from: url, hash: hash)
        do {
            let metadata = try await extract(Self.containerURL(for: relativePath))
            let book = Book(
                title: metadata.title ?? Self.filenameTitle(for: url),
                author: metadata.author,
                format: format,
                relativePath: relativePath,
                coverData: metadata.coverData
            )
            try await persistence.insert(book)
            return book
        } catch {
            ContainerFileStore.removeCopy(relativePath: relativePath)
            throw error
        }
    }

    /// Folder-of-mp3s path: scans and orders the parts first (a folder with nothing
    /// readable never touches the filesystem or persistence), then hashes, dedupes,
    /// copies (baking the resolved order into the copies' filenames), and reads metadata
    /// from the first copied part.
    private func importFolder(_ folderURL: URL) async throws -> Book {
        let parts = try await AudioMetadataExtractor.scanFolder(folderURL)
        let orderedURLs = parts.map(\.url)

        let hash = try ContainerFileStore.hash(ofOrderedFiles: orderedURLs)
        let prefix = ContainerFileStore.relativePathPrefix(hash: hash)
        if let existing = try await persistence.existingBook(relativePathPrefix: prefix) {
            return existing
        }

        let relativePath = try ContainerFileStore.copyFolder(orderedFiles: orderedURLs, hash: hash)
        do {
            let copiedFolderURL = Self.containerURL(for: relativePath)
            let copiedParts = ((try? FileManager.default.contentsOfDirectory(
                at: copiedFolderURL, includingPropertiesForKeys: nil
            )) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }
            guard let firstPart = copiedParts.first else {
                throw ImportError.folderHasNoSupportedAudio
            }
            let metadata = (try? await AudioMetadataExtractor.extract(from: firstPart)) ?? ImportedMetadata()
            let book = Book(
                title: metadata.title ?? folderURL.lastPathComponent,
                author: metadata.author,
                format: .audiobook,
                relativePath: relativePath,
                coverData: metadata.coverData
            )
            try await persistence.insert(book)
            return book
        } catch {
            ContainerFileStore.removeCopy(relativePath: relativePath)
            throw error
        }
    }

    private static func containerURL(for relativePath: String) -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent(relativePath)
    }

    private static func filenameTitle(for url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }

    /// Logs the engine-level diagnostic behind a failure -- `ImportError.description` is
    /// plain-language for the UI (Nielsen #9) and never includes it, so this is the only
    /// place the detailed `reason` (a Readium/PDFKit/AVFoundation error, a filesystem
    /// diagnostic, ...) is preserved, for debugging.
    private static func logDetailedReason(_ error: ImportError, for url: URL) {
        let detail: String
        switch error {
        case .corruptFile(let reason), .ioFailure(let reason):
            detail = reason
        case .unsupportedType, .emptyFile, .drmProtected, .folderHasNoSupportedAudio:
            detail = error.description
        }
        log.error("IMPORT_FAILED file=\(url.lastPathComponent, privacy: .public) reason=\(detail, privacy: .private)")
    }
}

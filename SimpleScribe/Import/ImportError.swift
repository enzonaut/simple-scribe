import Foundation

/// Failures the importer can surface for a single file. Every case carries enough
/// information for the UI to show a reason -- the plan's constraint that per-file
/// failures are surfaced, never swallowed -- without leaking engine-specific error types
/// (PDFKit/Readium/AVFoundation) across the import barricade.
///
/// `reason` on `.corruptFile`/`.ioFailure` is the detailed, engine-level diagnostic
/// (a Readium `PublicationOpenError` dump, an `NSError.localizedDescription`, ...): it
/// exists for logging (`BookImporter` logs it at the catch site), never for display.
/// `description` -- the only thing `ImportStatusBanner` shows -- is a fixed,
/// plain-language sentence per case (Nielsen #9: errors in plain language, not jargon),
/// deliberately never interpolating `reason`.
enum ImportError: Error, Equatable, CustomStringConvertible {
    /// Content didn't match any supported format's signature (sniffed, not by extension).
    case unsupportedType
    /// The source file has zero bytes.
    case emptyFile
    /// The content looked like a supported format, but a parser could not read it.
    /// `reason` is the underlying parser diagnostic, for logs only.
    case corruptFile(reason: String)
    /// The parser reported the content is protected (DRM/encrypted).
    case drmProtected
    /// A folder was selected but contains no readable audio files.
    case folderHasNoSupportedAudio
    /// Copying into the app container, or persisting the resulting Book, failed.
    /// `reason` is the underlying filesystem/persistence diagnostic, for logs only.
    case ioFailure(reason: String)

    var description: String {
        switch self {
        case .unsupportedType:
            return "This file type isn't supported."
        case .emptyFile:
            return "This file is empty."
        case .corruptFile:
            return "This file couldn't be read. It may be corrupted."
        case .drmProtected:
            return "This file is protected (DRM) and can't be imported."
        case .folderHasNoSupportedAudio:
            return "This folder has no supported audio files."
        case .ioFailure:
            return "This file couldn't be imported. Please try again."
        }
    }
}

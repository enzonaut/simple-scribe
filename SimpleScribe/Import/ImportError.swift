import Foundation

/// Failures the importer can surface for a single file. Every case carries enough
/// information for the UI to show a reason -- the plan's constraint that per-file
/// failures are surfaced, never swallowed -- without leaking engine-specific error types
/// (PDFKit/Readium/AVFoundation) across the import barricade.
enum ImportError: Error, Equatable, CustomStringConvertible {
    /// Content didn't match any supported format's signature (sniffed, not by extension).
    case unsupportedType
    /// The source file has zero bytes.
    case emptyFile
    /// The content looked like a supported format, but a parser could not read it.
    case corruptFile(reason: String)
    /// The parser reported the content is protected (DRM/encrypted).
    case drmProtected
    /// A folder was selected but contains no readable audio files.
    case folderHasNoSupportedAudio
    /// Copying into the app container, or persisting the resulting Book, failed.
    case ioFailure(reason: String)

    var description: String {
        switch self {
        case .unsupportedType:
            return "This file type isn't supported."
        case .emptyFile:
            return "This file is empty."
        case .corruptFile(let reason):
            return "This file couldn't be read (\(reason))."
        case .drmProtected:
            return "This file is protected (DRM) and can't be imported."
        case .folderHasNoSupportedAudio:
            return "This folder has no supported audio files."
        case .ioFailure(let reason):
            return "Import failed (\(reason))."
        }
    }
}

import XCTest
@testable import SimpleScribe

/// `ImportError.description` is the only thing the failure banner shows (Nielsen #9:
/// errors in plain language, not jargon) -- it must never leak the engine-internal
/// `reason` string (a Readium `PublicationOpenError` dump, an `NSError` description, a raw
/// filesystem diagnostic, ...) that `.corruptFile`/`.ioFailure` carry for logging only.
final class ImportErrorMessageTests: XCTestCase {
    func test_corruptFile_description_never_includes_the_raw_engine_reason() {
        let jargon = "PublicationOpenError.reading(ReadError.access(AccessError.fileSystem(FileSystemError.notFound(...))))"
        let error = ImportError.corruptFile(reason: jargon)

        XCTAssertFalse(error.description.contains(jargon), "the raw engine error must never reach the UI")
        XCTAssertEqual(error.description, "This file couldn't be read. It may be corrupted.")
    }

    func test_ioFailure_description_never_includes_the_raw_engine_reason() {
        let jargon = "Error Domain=NSCocoaErrorDomain Code=4 \"couldn't be copied because there is no such file\""
        let error = ImportError.ioFailure(reason: jargon)

        XCTAssertFalse(error.description.contains(jargon))
        XCTAssertEqual(error.description, "This file couldn't be imported. Please try again.")
    }

    func test_every_case_has_a_non_empty_plain_language_description() {
        let cases: [ImportError] = [
            .unsupportedType,
            .emptyFile,
            .corruptFile(reason: "anything"),
            .drmProtected,
            .folderHasNoSupportedAudio,
            .ioFailure(reason: "anything"),
        ]

        for error in cases {
            XCTAssertFalse(error.description.isEmpty, "a reason must be surfaced, never swallowed")
            XCTAssertFalse(error.description.lowercased().contains("error domain"), "no raw NSError formatting")
        }
    }
}

import XCTest
@testable import SimpleScribe

/// PB-1/PB-2: every surface that shows "how far along" a book is must read the percentage
/// through the one shared source of truth (`ReadingProgressFormatter` in
/// `SimpleScribeCore`), not a second hand-rolled rounding somewhere else. Direct source
/// rendering with `ViewInspector`-style introspection isn't available in this project (see
/// `ImportWiringTests`' own note on why it source-scans instead), so this suite proves the
/// wiring the same way that suite does: grep the exact call/type each surface must contain.
final class ReadingProgressWiringTests: XCTestCase {
    func test_PB_1_book_cell_reads_the_percentage_from_the_shared_formatter() throws {
        let source = try sourceOf("SimpleScribe/Features/Library/BookCell.swift")
        XCTAssertTrue(
            source.contains("ReadingProgressFormatter.percentageText(for:"),
            "BookCell must show the percentage via ReadingProgressFormatter, not its own rounding"
        )
    }

    func test_PB_2_pdf_reader_shows_the_shared_progress_title() throws {
        let source = try sourceOf("SimpleScribe/Features/Reader/PDFReaderView.swift")
        XCTAssertTrue(source.contains("ReaderProgressTitle("), "PDFReaderView must surface progress via the shared ReaderProgressTitle")
    }

    func test_PB_2_epub_reader_shows_the_shared_progress_title() throws {
        let source = try sourceOf("SimpleScribe/Features/Reader/EPUBReaderView.swift")
        XCTAssertTrue(source.contains("ReaderProgressTitle("), "EPUBReaderView must surface progress via the shared ReaderProgressTitle")
    }

    func test_PB_2_audio_player_shows_the_shared_progress_title() throws {
        let source = try sourceOf("SimpleScribe/Features/Player/AudioPlayerView.swift")
        XCTAssertTrue(source.contains("ReaderProgressTitle("), "AudioPlayerView must surface progress via the shared ReaderProgressTitle")
    }

    func test_PB_2_shared_progress_title_itself_uses_the_one_formatter() throws {
        let source = try sourceOf("SimpleScribe/Features/Reader/ReaderProgressTitle.swift")
        XCTAssertTrue(
            source.contains("ReadingProgressFormatter.percentageText(for:"),
            "ReaderProgressTitle must be the single call site all three readers funnel through"
        )
    }

    // MARK: - Helpers (mirrors ImportWiringTests.sourceOf)

    private func sourceOf(_ relativePath: String) throws -> String {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<2 { url.deleteLastPathComponent() } // .../SimpleScribeTests/File.swift -> repo root
        let fileURL = url.appendingPathComponent(relativePath)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw XCTSkip("source file not found at expected repo path: \(fileURL.path)")
        }
        return try String(contentsOf: fileURL, encoding: .utf8)
    }
}

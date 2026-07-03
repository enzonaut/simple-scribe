import XCTest
@testable import SimpleScribe

/// The barricade's first stage: content is sniffed, never trusted from a file extension.
final class FileKindSnifferTests: XCTestCase {
    func test_sniffs_pdf_by_content_even_with_misleading_extension() throws {
        let renamed = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try FileManager.default.copyItem(at: Fixtures.url("sample.pdf"), to: renamed)
        defer { try? FileManager.default.removeItem(at: renamed) }

        XCTAssertEqual(try FileKindSniffer.sniff(renamed), .pdf, "sniffing must trust content, not the .txt extension")
    }

    func test_sniffs_epub_by_zip_magic() throws {
        XCTAssertEqual(try FileKindSniffer.sniff(Fixtures.url("book.epub")), .epub)
    }

    func test_sniffs_m4b_by_ftyp_box() throws {
        XCTAssertEqual(try FileKindSniffer.sniff(Fixtures.url("book.m4b")), .audioFile)
    }

    func test_sniffs_mp3_by_id3_header() throws {
        let mp3 = Fixtures.url("folder-book").appendingPathComponent("a-first-on-disk.mp3")
        XCTAssertEqual(try FileKindSniffer.sniff(mp3), .audioFile)
    }

    func test_sniffs_directory_as_audio_folder_candidate() throws {
        XCTAssertEqual(try FileKindSniffer.sniff(Fixtures.url("folder-book")), .audioFolder)
    }

    func test_DW_2_2_empty_file_throws_before_any_parser_runs() {
        XCTAssertThrowsError(try FileKindSniffer.sniff(Fixtures.url("empty.bin"))) { error in
            XCTAssertEqual(error as? ImportError, .emptyFile)
        }
    }

    func test_DW_2_2_unsupported_content_throws() {
        XCTAssertThrowsError(try FileKindSniffer.sniff(Fixtures.url("unsupported.txt"))) { error in
            XCTAssertEqual(error as? ImportError, .unsupportedType)
        }
    }
}

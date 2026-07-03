import XCTest
import SwiftData
import SimpleScribeCore
@testable import SimpleScribe

/// DW-2.1 (one Book per supported format, with title/author/cover where present) and
/// DW-2.5 (missing metadata falls back to filename-as-title).
@MainActor
final class BookImporterFormatTests: XCTestCase {
    private var container: ModelContainer!
    private var importer: BookImporter!

    override func setUpWithError() throws {
        container = try LibrarySchema.makeInMemoryContainer()
        importer = BookImporter(modelContainer: container)
    }

    override func tearDown() {
        importer = nil
        container = nil
    }

    func test_DW_2_1_imports_pdf_with_metadata_and_cover() async throws {
        let report = await importer.importFiles([Fixtures.url("sample.pdf")])
        XCTAssertTrue(report.failures.isEmpty, "unexpected failures: \(report.failures)")
        let book = try XCTUnwrap(report.imported.first)
        XCTAssertEqual(book.title, "SimpleScribe Test PDF")
        XCTAssertEqual(book.author, "Fixture Author")
        XCTAssertEqual(book.format, .pdf)
        XCTAssertNotNil(book.coverData, "PDF cover should be a first-page thumbnail")
    }

    func test_DW_2_1_imports_epub_with_metadata_and_cover() async throws {
        let report = await importer.importFiles([Fixtures.url("book.epub")])
        XCTAssertTrue(report.failures.isEmpty, "unexpected failures: \(report.failures)")
        let book = try XCTUnwrap(report.imported.first)
        XCTAssertEqual(book.title, "SimpleScribe Import Fixture")
        XCTAssertEqual(book.author, "Fixture Author")
        XCTAssertEqual(book.format, .epub)
        XCTAssertNotNil(book.coverData, "EPUB cover should come from the manifest's cover-image item")
    }

    func test_DW_2_1_imports_m4b_with_metadata() async throws {
        let report = await importer.importFiles([Fixtures.url("book.m4b")])
        XCTAssertTrue(report.failures.isEmpty, "unexpected failures: \(report.failures)")
        let book = try XCTUnwrap(report.imported.first)
        XCTAssertEqual(book.title, "SimpleScribe Test Audiobook")
        XCTAssertEqual(book.author, "Fixture Narrator")
        XCTAssertEqual(book.format, .audiobook)
        // The fixture has no embedded artwork -- DW-2.1 says "cover where present"; this
        // format legitimately has none here, verified separately by the PDF/EPUB cases.
    }

    func test_DW_2_1_imports_mp3_folder_as_one_book_ordered_by_track_number() async throws {
        let report = await importer.importFiles([Fixtures.url("folder-book")])
        XCTAssertTrue(report.failures.isEmpty, "unexpected failures: \(report.failures)")
        XCTAssertEqual(report.imported.count, 1, "a whole folder becomes exactly one Book")
        let book = try XCTUnwrap(report.imported.first)
        XCTAssertEqual(book.format, .audiobook)
        XCTAssertEqual(book.title, "Part One", "title comes from the first part BY TRACK NUMBER, not on-disk order")
        XCTAssertEqual(book.author, "Folder Author")

        // Track tags are 1/2/3 on files named b-/a-/c- respectively (on-disk order is
        // b, a, c); the copy must preserve resolved track order, not filename order.
        let copiedNames = try copiedPartNames(of: book)
        XCTAssertEqual(copiedNames.count, 3)
        XCTAssertTrue(copiedNames[0].contains("b-second-on-disk"), "track 1 copied first")
        XCTAssertTrue(copiedNames[1].contains("a-first-on-disk"), "track 2 copied second")
        XCTAssertTrue(copiedNames[2].contains("c-third-on-disk"), "track 3 copied third")
    }

    func test_DW_2_1_mp3_folder_without_tags_falls_back_to_natural_filename_order() async throws {
        let report = await importer.importFiles([Fixtures.url("folder-book-no-tags")])
        XCTAssertTrue(report.failures.isEmpty, "unexpected failures: \(report.failures)")
        let book = try XCTUnwrap(report.imported.first)

        let copiedNames = try copiedPartNames(of: book)
        XCTAssertEqual(copiedNames.count, 3)
        XCTAssertTrue(copiedNames[0].contains("track1.mp3"))
        XCTAssertTrue(copiedNames[1].contains("track2.mp3"))
        XCTAssertTrue(copiedNames[2].contains("track10.mp3"), "natural order: track2 sorts before track10")
    }

    func test_DW_2_5_pdf_missing_title_uses_filename() async throws {
        let report = await importer.importFiles([Fixtures.url("sample-no-title.pdf")])
        XCTAssertTrue(report.failures.isEmpty, "unexpected failures: \(report.failures)")
        let book = try XCTUnwrap(report.imported.first)
        XCTAssertEqual(book.title, "sample-no-title")
        XCTAssertNil(book.author)
    }

    func test_DW_2_5_mp3_folder_missing_title_uses_folder_name() async throws {
        let report = await importer.importFiles([Fixtures.url("folder-book-no-tags")])
        XCTAssertTrue(report.failures.isEmpty, "unexpected failures: \(report.failures)")
        let book = try XCTUnwrap(report.imported.first)
        XCTAssertEqual(book.title, "folder-book-no-tags", "no ID3 title on any part -> folder name")
    }

    // MARK: - Helpers

    private func copiedPartNames(of book: Book) throws -> [String] {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let folderURL = documents.appendingPathComponent(book.relativePath)
        return try FileManager.default.contentsOfDirectory(atPath: folderURL.path).sorted()
    }
}

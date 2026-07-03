import XCTest
import SwiftData
import SimpleScribeCore
@testable import SimpleScribe

/// DW-2.2: a corrupt/unsupported file is rejected with a reason; no partial Book or
/// orphan file remains. Plus the plan's explicit batch edge case: one bad file must not
/// abort the rest.
@MainActor
final class BookImporterRejectionTests: XCTestCase {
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

    func test_DW_2_2_corrupt_pdf_rejected_no_orphan() async throws {
        let before = booksDirectoryEntryCount()
        let report = await importer.importFiles([Fixtures.url("corrupt.pdf")])

        XCTAssertTrue(report.imported.isEmpty)
        guard case .corruptFile = report.failures.first?.1 else {
            return XCTFail("expected .corruptFile, got \(String(describing: report.failures.first?.1))")
        }
        XCTAssertEqual(booksDirectoryEntryCount(), before, "no orphan copy left behind")
        XCTAssertEqual(LibraryStore(container: container).allBooks().count, 0, "no partial Book left behind")
    }

    func test_DW_2_2_corrupt_epub_rejected_no_orphan() async throws {
        let before = booksDirectoryEntryCount()
        let report = await importer.importFiles([Fixtures.url("corrupt.epub")])

        XCTAssertTrue(report.imported.isEmpty)
        guard case .corruptFile = report.failures.first?.1 else {
            return XCTFail("expected .corruptFile, got \(String(describing: report.failures.first?.1))")
        }
        XCTAssertEqual(booksDirectoryEntryCount(), before, "no orphan copy left behind")
        XCTAssertEqual(LibraryStore(container: container).allBooks().count, 0)
    }

    func test_DW_2_2_unsupported_type_rejected_with_reason() async throws {
        let report = await importer.importFiles([Fixtures.url("unsupported.txt")])

        XCTAssertTrue(report.imported.isEmpty)
        XCTAssertEqual(report.failures.first?.1, .unsupportedType)
        XCTAssertFalse(report.failures.first!.1.description.isEmpty, "a reason must be surfaced, never swallowed")
    }

    func test_DW_2_2_zero_byte_file_rejected() async throws {
        let report = await importer.importFiles([Fixtures.url("empty.bin")])

        XCTAssertTrue(report.imported.isEmpty)
        XCTAssertEqual(report.failures.first?.1, .emptyFile)
    }

    func test_DW_2_2_empty_mp3_folder_rejected_without_touching_disk_or_store() async throws {
        let emptyFolder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: emptyFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: emptyFolder) }

        let before = booksDirectoryEntryCount()
        let report = await importer.importFiles([emptyFolder])

        XCTAssertTrue(report.imported.isEmpty)
        XCTAssertEqual(report.failures.first?.1, .folderHasNoSupportedAudio)
        XCTAssertEqual(booksDirectoryEntryCount(), before)
        XCTAssertEqual(LibraryStore(container: container).allBooks().count, 0)
    }

    func test_DW_2_2_bad_file_in_batch_does_not_abort_the_rest() async throws {
        let goodPDF = Fixtures.url("sample.pdf")
        let badPDF = Fixtures.url("corrupt.pdf")
        let goodEPUB = Fixtures.url("book.epub")

        let report = await importer.importFiles([goodPDF, badPDF, goodEPUB])

        XCTAssertEqual(report.imported.count, 2, "the two good files still import despite the bad one")
        XCTAssertEqual(Set(report.imported.map(\.title)), ["SimpleScribe Test PDF", "SimpleScribe Import Fixture"])
        XCTAssertEqual(report.failures.count, 1)
        XCTAssertEqual(report.failures.first?.0, badPDF)
    }

    // MARK: - Helpers

    private func booksDirectoryEntryCount() -> Int {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let booksDir = documents.appendingPathComponent("Books")
        return (try? FileManager.default.contentsOfDirectory(atPath: booksDir.path).count) ?? 0
    }
}

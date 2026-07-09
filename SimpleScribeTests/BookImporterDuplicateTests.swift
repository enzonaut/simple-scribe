import XCTest
import SwiftData
import SimpleScribeCore
@testable import SimpleScribe

/// DW-2.3: re-importing the same file creates no duplicate Book.
@MainActor
final class BookImporterDuplicateTests: XCTestCase {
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

    func test_DW_2_3_reimporting_identical_file_creates_no_duplicate() async throws {
        let url = Fixtures.url("sample.pdf")
        _ = await importer.importFiles([url])

        let second = await importer.importFiles([url])

        XCTAssertTrue(second.failures.isEmpty)
        XCTAssertEqual(second.imported.count, 1)
        XCTAssertEqual(LibraryStore(container: container).allBooks().count, 1, "still exactly one Book after re-import")
    }

    func test_DW_2_3_reimport_returns_the_existing_book_not_a_new_one() async throws {
        let url = Fixtures.url("sample.pdf")
        let first = await importer.importFiles([url])
        let firstBook = try XCTUnwrap(first.imported.first)

        let second = await importer.importFiles([url])
        let secondBook = try XCTUnwrap(second.imported.first)

        XCTAssertEqual(firstBook.id, secondBook.id, "re-import must hand back the same Book, not create a new one")
    }

    func test_DW_2_3_reimporting_identical_mp3_folder_creates_no_duplicate() async throws {
        let url = Fixtures.url("folder-book")
        _ = await importer.importFiles([url])

        let second = await importer.importFiles([url])

        XCTAssertEqual(second.imported.count, 1)
        XCTAssertEqual(LibraryStore(container: container).allBooks().count, 1)
    }

    func test_different_files_of_the_same_format_are_not_treated_as_duplicates() async throws {
        let report = await importer.importFiles([Fixtures.url("sample.pdf"), Fixtures.url("sample-no-title.pdf")])

        XCTAssertTrue(report.failures.isEmpty)
        XCTAssertEqual(report.imported.count, 2, "distinct content must not collide as a false duplicate")
    }
}

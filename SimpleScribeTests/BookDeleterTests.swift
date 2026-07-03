import XCTest
import SwiftData
import SimpleScribeCore
@testable import SimpleScribe

/// DW-3.6: deleting a book removes both its `LibraryStore` record and its on-disk
/// container files. Uses a real imported fixture (same pattern as
/// `BookImporterFormatTests`) so the container file genuinely exists on disk before
/// deletion, proving `BookDeleter` reaches the real `Books/<hash>/...` directory
/// `ContainerFileStore` creates -- not just the SwiftData half.
@MainActor
final class BookDeleterTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LibraryStore!

    override func setUpWithError() throws {
        container = try LibrarySchema.makeInMemoryContainer()
        store = LibraryStore(container: container)
    }

    override func tearDown() {
        store = nil
        container = nil
    }

    private func containerFileExists(for book: Book) -> Bool {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return FileManager.default.fileExists(atPath: documents.appendingPathComponent(book.relativePath).path)
    }

    /// The importer persists through its own background `ImportPersistence` context, a
    /// separate `ModelContext` over the same container -- so a `Book` straight out of an
    /// `ImportReport` does not belong to `store`'s context. In the real app this never
    /// happens: `LibraryViewModel` only ever hands `BookDeleter` a book it got from
    /// `store.allBooks()`/`books(filter:)` in the first place. Mirror that here by
    /// re-fetching through `store` before deleting, the same way production code does.
    private func storeBook(withTitle title: String) throws -> Book {
        try XCTUnwrap(store.allBooks().first { $0.title == title })
    }

    func test_DW_3_6_delete_removes_book_record_and_container_file() async throws {
        let importer = BookImporter(modelContainer: container)
        let report = await importer.importFiles([Fixtures.url("sample.pdf")])
        let importedBook = try XCTUnwrap(report.imported.first)
        XCTAssertTrue(containerFileExists(for: importedBook), "precondition: the imported file must actually exist on disk")

        let book = try storeBook(withTitle: importedBook.title)
        try BookDeleter.delete(book, from: store)

        XCTAssertTrue(store.allBooks().isEmpty, "the book must be gone from the library")
        XCTAssertFalse(containerFileExists(for: importedBook), "the container file must be removed from disk")
    }

    func test_DW_3_6_delete_does_not_touch_other_books() async throws {
        let importer = BookImporter(modelContainer: container)
        let report = await importer.importFiles([Fixtures.url("sample.pdf"), Fixtures.url("book.epub")])
        XCTAssertEqual(report.imported.count, 2)
        let importedPDF = try XCTUnwrap(report.imported.first { $0.format == .pdf })
        let importedEPUB = try XCTUnwrap(report.imported.first { $0.format == .epub })

        let pdf = try storeBook(withTitle: importedPDF.title)
        try BookDeleter.delete(pdf, from: store)

        XCTAssertEqual(store.allBooks().map(\.title), [importedEPUB.title])
        XCTAssertTrue(containerFileExists(for: importedEPUB), "the surviving book's file must be untouched")
    }

    func test_DW_3_6_delete_is_idempotent_about_already_missing_files() async throws {
        // A book whose container file was already removed out-of-band (e.g. a prior
        // partial cleanup) must still have its record deleted cleanly -- file removal is
        // deliberately best-effort (see BookDeleter's doc comment).
        let importer = BookImporter(modelContainer: container)
        let report = await importer.importFiles([Fixtures.url("sample.pdf")])
        let importedBook = try XCTUnwrap(report.imported.first)
        ContainerFileStore.removeCopy(relativePath: importedBook.relativePath) // simulate an already-missing file
        XCTAssertFalse(containerFileExists(for: importedBook))

        let book = try storeBook(withTitle: importedBook.title)
        XCTAssertNoThrow(try BookDeleter.delete(book, from: store))
        XCTAssertTrue(store.allBooks().isEmpty)
    }
}

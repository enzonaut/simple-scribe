import XCTest
import SimpleScribeCore
@testable import SimpleScribe

/// DW-4.2 (a valid EPUB loads) / DW-4.4 (missing vs. unrenderable classification), all
/// without rendering anything -- `EPUBBookLoader` is deliberately separate from the view.
final class EPUBBookLoaderTests: XCTestCase {
    func test_valid_epub_loads() async throws {
        let book = try ReaderFixturePlacement.placeFixture("book.epub", format: .epub)
        defer { ReaderFixturePlacement.remove(book) }

        switch await EPUBBookLoader.load(book) {
        case .success(let publication):
            XCTAssertFalse(publication.readingOrder.isEmpty)
        case .failure(let error):
            XCTFail("expected success, got \(error)")
        }
    }

    func test_DW_4_4_missing_file_returns_fileMissing() async {
        let book = Book(title: "Ghost", format: .epub, relativePath: "Books/does-not-exist-\(UUID().uuidString)/ghost.epub")

        guard case .failure(let error) = await EPUBBookLoader.load(book) else {
            return XCTFail("expected failure for a missing file")
        }
        XCTAssertEqual(error, .fileMissing)
    }

    func test_DW_4_4_corrupt_file_returns_unrenderable() async throws {
        let book = try ReaderFixturePlacement.placeFixture("corrupt.epub", format: .epub)
        defer { ReaderFixturePlacement.remove(book) }

        guard case .failure(let error) = await EPUBBookLoader.load(book) else {
            return XCTFail("expected failure for a corrupt file")
        }
        guard case .unrenderable = error else {
            return XCTFail("expected .unrenderable, got \(error)")
        }
    }
}

import XCTest
import SimpleScribeCore
@testable import SimpleScribe

/// DW-4.1 (a valid PDF loads) / DW-4.4 (missing vs. unrenderable classification), all
/// without rendering anything -- `PDFBookLoader` is deliberately separate from the view.
final class PDFBookLoaderTests: XCTestCase {
    func test_valid_pdf_loads() throws {
        let book = try ReaderFixturePlacement.placeFixture("sample.pdf", format: .pdf)
        defer { ReaderFixturePlacement.remove(book) }

        switch PDFBookLoader.load(book) {
        case .success(let document):
            XCTAssertGreaterThan(document.pageCount, 0)
        case .failure(let error):
            XCTFail("expected success, got \(error)")
        }
    }

    func test_DW_4_4_missing_file_returns_fileMissing() {
        let book = Book(title: "Ghost", format: .pdf, relativePath: "Books/does-not-exist-\(UUID().uuidString)/ghost.pdf")

        guard case .failure(let error) = PDFBookLoader.load(book) else {
            return XCTFail("expected failure for a missing file")
        }
        XCTAssertEqual(error, .fileMissing)
    }

    func test_DW_4_4_corrupt_file_returns_unrenderable() throws {
        let book = try ReaderFixturePlacement.placeFixture("corrupt.pdf", format: .pdf)
        defer { ReaderFixturePlacement.remove(book) }

        guard case .failure(let error) = PDFBookLoader.load(book) else {
            return XCTFail("expected failure for a corrupt file")
        }
        guard case .unrenderable = error else {
            return XCTFail("expected .unrenderable, got \(error)")
        }
    }
}

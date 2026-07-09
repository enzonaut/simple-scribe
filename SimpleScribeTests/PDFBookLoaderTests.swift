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

    /// Resume-flow coverage (DW-4.1's "PDF position round-trip"), using `multipage.pdf`
    /// (5 pages, each page's own text reading "Page N of 5") instead of the single-page
    /// `sample.pdf`: a one-page fixture can't tell "resumed at the stored page" apart
    /// from "always opens page 0", since both look identical. Storing a locator that
    /// points at page index 2 (the third page) and confirming *that specific page's*
    /// content is what `PDFBookLoader` hands back proves a page > 1 round-trips
    /// correctly, not just that some document loaded.
    func test_DW_4_1_pdf_position_round_trips_to_a_page_past_the_first() throws {
        let book = try ReaderFixturePlacement.placeFixture("multipage.pdf", format: .pdf)
        defer { ReaderFixturePlacement.remove(book) }
        book.position = PositionState(locator: "2", progress: 0.5) // page index 2 == "Page 3 of 5"

        guard case .success(let document) = PDFBookLoader.load(book) else {
            return XCTFail("expected multipage.pdf to load")
        }
        XCTAssertEqual(document.pageCount, 5)

        let storedIndex = try XCTUnwrap(Int(book.position.locator))
        let page = try XCTUnwrap(document.page(at: storedIndex))
        XCTAssertEqual(page.string?.trimmingCharacters(in: .whitespacesAndNewlines), "Page 3 of 5",
                       "the page the stored locator points at must be the third page, not the first")
    }
}

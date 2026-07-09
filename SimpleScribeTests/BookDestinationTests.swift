import XCTest
import SimpleScribeCore
@testable import SimpleScribe

/// The navigation seam's pure, unit-testable half: `BookDestination.kind(for:)` must
/// route every `BookFormat` to its matching `BookDestinationKind` (Phases 4-5 rely on
/// this exact mapping never drifting when they replace the placeholder view bodies).
final class BookDestinationTests: XCTestCase {
    private func makeBook(format: BookFormat) -> Book {
        Book(title: "Test", format: format, relativePath: "test.\(format.rawValue)")
    }

    func test_pdf_routes_to_pdf_kind() {
        XCTAssertEqual(BookDestination.kind(for: makeBook(format: .pdf)), .pdf)
    }

    func test_epub_routes_to_epub_kind() {
        XCTAssertEqual(BookDestination.kind(for: makeBook(format: .epub)), .epub)
    }

    func test_audiobook_routes_to_audiobook_kind() {
        XCTAssertEqual(BookDestination.kind(for: makeBook(format: .audiobook)), .audiobook)
    }

    func test_every_format_case_has_a_distinct_matching_kind() {
        // Exhaustiveness guard: if BookFormat ever gains a case, this fails loudly rather
        // than silently falling through to a default.
        let kinds = BookFormat.allCases.map { BookDestination.kind(for: makeBook(format: $0)) }
        XCTAssertEqual(Set(kinds).count, BookFormat.allCases.count, "every format must route to its own distinct destination kind")
    }
}

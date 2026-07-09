import XCTest
import SimpleScribeCore
@testable import SimpleScribe

/// PB-4: importing an audio file while on the Books tab (or vice versa) must give the user
/// a cue that the book landed in the other tab, since the current tab's grid won't show it.
final class ImportDestinationHintTests: XCTestCase {
    private func book(_ title: String, format: BookFormat) -> Book {
        Book(title: title, format: format, relativePath: "\(title).\(format.rawValue)")
    }

    func test_PB_4_no_hint_when_every_imported_book_matches_the_current_tab() {
        let imported = [book("A", format: .pdf), book("B", format: .epub)]
        XCTAssertNil(ImportDestinationHint.text(for: imported, currentTab: .books))
    }

    func test_PB_4_hint_when_an_audiobook_is_imported_while_on_the_books_tab() {
        let imported = [book("A", format: .pdf), book("B", format: .audiobook)]
        XCTAssertEqual(ImportDestinationHint.text(for: imported, currentTab: .books), "1 book went to the Audio tab.")
    }

    func test_PB_4_hint_when_a_pdf_is_imported_while_on_the_audio_tab() {
        let imported = [book("A", format: .pdf)]
        XCTAssertEqual(ImportDestinationHint.text(for: imported, currentTab: .audio), "1 book went to the Books tab.")
    }

    func test_PB_4_hint_pluralizes_for_more_than_one_book() {
        let imported = [book("A", format: .audiobook), book("B", format: .audiobook), book("C", format: .pdf)]
        XCTAssertEqual(ImportDestinationHint.text(for: imported, currentTab: .books), "2 books went to the Audio tab.")
    }

    func test_PB_4_no_hint_for_an_empty_import() {
        XCTAssertNil(ImportDestinationHint.text(for: [], currentTab: .books))
    }
}

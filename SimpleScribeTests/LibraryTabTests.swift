import XCTest
import SimpleScribeCore
@testable import SimpleScribe

/// PB-3: the tab a book belongs in is purely a function of its format, and the two tabs'
/// format sets must partition `BookFormat` with no overlap and no gap.
final class LibraryTabTests: XCTestCase {
    func test_PB_3_books_tab_scopes_to_pdf_and_epub() {
        XCTAssertEqual(LibraryTab.books.formats, [.pdf, .epub])
    }

    func test_PB_3_audio_tab_scopes_to_audiobook() {
        XCTAssertEqual(LibraryTab.audio.formats, [.audiobook])
    }

    func test_PB_3_every_format_belongs_to_exactly_one_tab() {
        for format in BookFormat.allCases {
            let matchingTabs = LibraryTab.allCases.filter { $0.formats.contains(format) }
            XCTAssertEqual(matchingTabs.count, 1, "\(format) must belong to exactly one tab, found in \(matchingTabs)")
        }
    }

    func test_PB_4_containing_routes_each_format_to_its_tab() {
        XCTAssertEqual(LibraryTab.containing(.pdf), .books)
        XCTAssertEqual(LibraryTab.containing(.epub), .books)
        XCTAssertEqual(LibraryTab.containing(.audiobook), .audio)
    }
}

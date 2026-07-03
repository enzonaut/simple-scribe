import XCTest
import SimpleScribeCore
@testable import SimpleScribe

/// DW-5.1: an mp3-folder book's parts must be built in play order (baked into the `NNNN-`
/// filename prefix by Phase 2's `ContainerFileStore.copyFolder`); a single-file audiobook
/// is exactly one part.
final class PartListBuilderTests: XCTestCase {
    func test_DW_5_1_single_file_book_has_exactly_one_part() throws {
        let book = try ReaderFixturePlacement.placeFixture("book.m4b", format: .audiobook)
        defer { ReaderFixturePlacement.remove(book) }

        let parts = PartListBuilder.parts(for: book)
        XCTAssertEqual(parts.count, 1)
        XCTAssertEqual(parts.first?.url, BookFileResolver.url(for: book))
    }

    func test_DW_5_1_folder_book_produces_parts_in_filename_order() throws {
        let book = try PlaybackTestSupport.placeFolderFixture("folder-book")
        defer { PlaybackTestSupport.remove(book) }

        let parts = PartListBuilder.parts(for: book)
        XCTAssertEqual(parts.count, 3)
        XCTAssertEqual(parts.map(\.url.lastPathComponent), [
            "a-first-on-disk.mp3", "b-second-on-disk.mp3", "c-third-on-disk.mp3",
        ], "parts must be in on-disk filename order, exactly matching the play order Phase 2 baked in at import")
        XCTAssertEqual(parts.map(\.id), [0, 1, 2], "ids are sequential positions, usable directly as part indices")
    }

    func test_display_titles_strip_the_order_prefix_and_extension() throws {
        // Simulates a real imported folder book, whose parts carry ContainerFileStore's
        // "NNNN-<original filename>" prefix.
        let book = try PlaybackTestSupport.placeFolderFixture("folder-book-no-tags")
        defer { PlaybackTestSupport.remove(book) }

        let parts = PartListBuilder.parts(for: book)
        XCTAssertEqual(parts.count, 3)
        for part in parts {
            XCTAssertFalse(part.title.contains("."), "extension should be stripped: \(part.title)")
        }
    }

    func test_DW_4_4_missing_file_produces_no_parts() {
        let book = Book(title: "Missing", format: .audiobook, relativePath: "Books/does-not-exist-\(UUID().uuidString)")
        XCTAssertEqual(PartListBuilder.parts(for: book), [])
    }
}

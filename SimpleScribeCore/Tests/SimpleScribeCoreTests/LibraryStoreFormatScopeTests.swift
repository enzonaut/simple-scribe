import XCTest
import SwiftData
@testable import SimpleScribeCore

/// PB-3: the Books/Audio tab scope is just `LibraryFilter.formats` composing with every
/// other stage `LibraryStoreFilterTests`/`LibraryStoreSearchTests` already prove (include/
/// exclude/search) -- this suite pins the format stage itself and its composition with them.
@MainActor
final class LibraryStoreFormatScopeTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var store: LibraryStore!

    override func setUpWithError() throws {
        container = try LibrarySchema.makeInMemoryContainer()
        context = ModelContext(container)
        store = LibraryStore(context: context)
    }

    override func tearDown() {
        store = nil; context = nil; container = nil
    }

    @discardableResult
    private func makeBook(_ title: String, format: BookFormat, author: String? = nil, in collections: [BookCollection] = []) -> Book {
        let book = Book(title: title, author: author, format: format, relativePath: "\(title).\(format.rawValue)", collections: collections)
        context.insert(book)
        try? context.save()
        return book
    }

    func test_PB_3_empty_formats_returns_every_format() {
        makeBook("A PDF", format: .pdf)
        makeBook("An EPUB", format: .epub)
        makeBook("An Audiobook", format: .audiobook)

        let result = store.books(filter: LibraryFilter()) // empty formats = no restriction
        XCTAssertEqual(Set(result.map(\.title)), ["A PDF", "An EPUB", "An Audiobook"])
    }

    func test_PB_3_books_tab_scope_matches_pdf_and_epub_only() {
        makeBook("A PDF", format: .pdf)
        makeBook("An EPUB", format: .epub)
        makeBook("An Audiobook", format: .audiobook)

        let result = store.books(filter: LibraryFilter(formats: [.pdf, .epub]))
        XCTAssertEqual(Set(result.map(\.title)), ["A PDF", "An EPUB"])
    }

    func test_PB_3_audio_tab_scope_matches_audiobooks_only() {
        makeBook("A PDF", format: .pdf)
        makeBook("An EPUB", format: .epub)
        makeBook("An Audiobook", format: .audiobook)

        let result = store.books(filter: LibraryFilter(formats: [.audiobook]))
        XCTAssertEqual(result.map(\.title), ["An Audiobook"])
    }

    func test_PB_3_format_scope_composes_with_include_exclude() throws {
        let fiction = try store.createCollection(name: "Fiction")
        let dnf = try store.createCollection(name: "DidNotFinish")
        makeBook("Dune", format: .epub, in: [fiction])
        makeBook("Dune Audio", format: .audiobook, in: [fiction])
        makeBook("Old Read", format: .epub, in: [fiction, dnf])

        let result = store.books(filter: LibraryFilter(include: [fiction.id], exclude: [dnf.id], formats: [.epub, .pdf]))
        XCTAssertEqual(result.map(\.title), ["Dune"], "audiobook excluded by format scope, DNF excluded by exclusion-wins")
    }

    func test_PB_3_format_scope_composes_with_search() {
        makeBook("Dune", format: .epub, author: "Herbert")
        makeBook("Dune", format: .audiobook, author: "Herbert")

        let result = store.books(filter: LibraryFilter(search: "dune", formats: [.audiobook]))
        XCTAssertEqual(result.map(\.format), [.audiobook])
    }

    func test_PB_3_format_scope_can_return_empty_when_a_tab_has_no_matching_books() {
        makeBook("A PDF", format: .pdf)
        let result = store.books(filter: LibraryFilter(formats: [.audiobook]))
        XCTAssertTrue(result.isEmpty)
    }
}

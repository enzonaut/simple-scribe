import XCTest
import SimpleScribeCore
@testable import SimpleScribe

final class BookFileResolverTests: XCTestCase {
    private var testRelativePath: String?

    override func tearDown() {
        if let testRelativePath {
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            try? FileManager.default.removeItem(at: documents.appendingPathComponent(testRelativePath).deletingLastPathComponent())
        }
        testRelativePath = nil
    }

    private func makeBook(relativePath: String) -> Book {
        Book(title: "Test", format: .pdf, relativePath: relativePath)
    }

    func test_url_resolves_relative_to_the_documents_directory() {
        let book = makeBook(relativePath: "Books/abc/test.pdf")
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        XCTAssertEqual(BookFileResolver.url(for: book), documents.appendingPathComponent("Books/abc/test.pdf"))
    }

    func test_DW_4_4_exists_is_false_when_no_file_is_present() {
        let book = makeBook(relativePath: "Books/does-not-exist-\(UUID().uuidString)/missing.pdf")
        XCTAssertFalse(BookFileResolver.exists(book))
    }

    func test_exists_is_true_when_the_file_is_present() throws {
        let relativePath = "Books/reader-resolver-\(UUID().uuidString)/present.pdf"
        testRelativePath = relativePath
        let book = makeBook(relativePath: relativePath)
        let url = BookFileResolver.url(for: book)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("test".utf8).write(to: url)

        XCTAssertTrue(BookFileResolver.exists(book))
    }
}

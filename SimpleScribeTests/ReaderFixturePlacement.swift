import Foundation
import SimpleScribeCore
@testable import SimpleScribe

/// Copies a bundled fixture into the Documents directory at a throwaway relative path so
/// the reader loader tests exercise the exact `BookFileResolver` contract (documents-
/// relative path) real imported books use, without depending on `ContainerFileStore`'s
/// hashing scheme -- that convention belongs to Phase 2's importer, not this phase's readers.
enum ReaderFixturePlacement {
    @discardableResult
    static func placeFixture(_ name: String, format: BookFormat) throws -> Book {
        let relativePath = "Books/reader-test-\(UUID().uuidString)/\(name)"
        let destination = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: Fixtures.url(name), to: destination)
        return Book(title: name, format: format, relativePath: relativePath)
    }

    static func remove(_ book: Book) {
        try? FileManager.default.removeItem(at: BookFileResolver.url(for: book).deletingLastPathComponent())
    }
}

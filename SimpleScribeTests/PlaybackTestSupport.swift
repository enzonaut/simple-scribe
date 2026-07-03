import Foundation
import SimpleScribeCore
@testable import SimpleScribe

/// Shared test helpers for the Phase 5 audio-player suite.
enum PlaybackTestSupport {
    /// Polls `condition` until it's true or `timeout` elapses, instead of a single fixed
    /// sleep -- `PlaybackService.load(_:)` reads real audio-file durations/chapters on a
    /// background `Task`, and decode time varies by machine/CI load, so a fixed sleep would
    /// either be flaky (too short) or slow every run (padded long). Generous timeout (Code
    /// Complete margin convention): real work here is a couple of seconds of tiny fixture
    /// audio at most.
    static func waitUntil(timeout: TimeInterval = 5, _ condition: @escaping () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// Copies a bundled fixture *folder* (e.g. `folder-book`) into the Documents directory
    /// at a throwaway relative path, mirroring `ReaderFixturePlacement`'s role for single
    /// files -- needed because a folder-of-mp3s audiobook's `relativePath` resolves to a
    /// directory, not a file (Phase 2's `ContainerFileStore.copyFolder` convention).
    @discardableResult
    static func placeFolderFixture(_ name: String, title: String = "Test Audiobook") throws -> Book {
        let relativePath = "Books/playback-test-\(UUID().uuidString)"
        let destination = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: Fixtures.url(name), to: destination)
        return Book(title: title, format: .audiobook, relativePath: relativePath)
    }

    /// Removes a book placed by `placeFolderFixture` or `ReaderFixturePlacement.placeFixture`.
    static func remove(_ book: Book) {
        let url = BookFileResolver.url(for: book)
        // A folder book's relativePath IS the directory; a single-file book's is the file
        // inside a throwaway directory -- removing one level up covers both without caring
        // which shape this particular book is.
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}

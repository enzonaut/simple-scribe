import AVFoundation
import XCTest
import SimpleScribeCore
@testable import SimpleScribe

/// DW-5.1 ("an m4b plays with its chapter list") and the plan's named fallback for its
/// MEDIUM-confidence assumption ("m4b chapter metadata readable via AVAsset" -> "single-
/// chapter fallback"). Split per `ChapterListLoader`'s own split: the real-fixture test
/// proves the fallback path against actual audio (the bundled `book.m4b` has no embedded
/// chapter metadata -- confirmed by reading `make-fixtures.sh`/`stamp-metadata.swift`,
/// which only stamp title/artist); the synthetic-input tests prove the has-chapters mapping
/// without needing a chaptered fixture that doesn't exist in this repo.
final class ChapterListLoaderTests: XCTestCase {
    // MARK: - Real fixture: fallback path

    func test_DW_5_1_book_m4b_has_no_chapter_metadata_and_falls_back_to_one_chapter() async throws {
        let asset = AVURLAsset(url: Fixtures.url("book.m4b"))
        let chapters = await ChapterListLoader.load(from: asset)

        XCTAssertEqual(chapters.count, 1, "book.m4b has no embedded chapters -- must fall back to a single chapter")
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(chapters[0].start, 0)
        XCTAssertEqual(chapters[0].duration, duration, accuracy: 0.05)
    }

    // MARK: - Synthetic input: has-chapters mapping (pure, no real chaptered asset needed)

    func test_DW_5_1_raw_chapters_map_to_playback_chapters_in_order() {
        let raw: [(title: String, start: TimeInterval, duration: TimeInterval)] = [
            (title: "Prologue", start: 0, duration: 60),
            (title: "Chapter One", start: 60, duration: 120),
        ]
        let chapters = ChapterListLoader.chapters(from: raw, totalDuration: 180)

        XCTAssertEqual(chapters.count, 2)
        XCTAssertEqual(chapters[0], PlaybackChapter(id: 0, title: "Prologue", start: 0, duration: 60))
        XCTAssertEqual(chapters[1], PlaybackChapter(id: 1, title: "Chapter One", start: 60, duration: 120))
    }

    func test_empty_raw_chapters_falls_back_to_a_single_chapter_spanning_total_duration() {
        let chapters = ChapterListLoader.chapters(from: [], totalDuration: 42)
        XCTAssertEqual(chapters, [PlaybackChapter(id: 0, title: "Full Book", start: 0, duration: 42)])
    }

    func test_fallback_never_produces_a_negative_duration() {
        let chapters = ChapterListLoader.fallback(duration: -5)
        XCTAssertEqual(chapters[0].duration, 0)
    }
}

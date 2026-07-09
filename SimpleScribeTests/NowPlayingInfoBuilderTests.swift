import MediaPlayer
import XCTest
import SimpleScribeCore
@testable import SimpleScribe

/// DW-5.4 ("lock screen shows metadata"): the payload shape `NowPlayingInfoBuilder` hands
/// to `MPNowPlayingInfoCenter` is unit-testable even though the real Now Playing Center
/// singleton isn't (see `PlaybackServiceTests` for the wiring-level, source-scan-backed
/// evidence).
final class NowPlayingInfoBuilderTests: XCTestCase {
    private func makeBook(author: String? = "Test Author") -> Book {
        Book(title: "Test Book", author: author, format: .audiobook, relativePath: "book.m4b")
    }

    func test_DW_5_4_info_includes_title_author_and_timing() {
        let info = NowPlayingInfoBuilder.info(
            book: makeBook(), chapter: nil, elapsedInPart: 12.5, partDuration: 300,
            rate: 1.25, isPlaying: true
        )

        XCTAssertEqual(info[MPMediaItemPropertyTitle] as? String, "Test Book")
        XCTAssertEqual(info[MPMediaItemPropertyArtist] as? String, "Test Author")
        XCTAssertEqual(info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? TimeInterval, 12.5)
        XCTAssertEqual(info[MPMediaItemPropertyPlaybackDuration] as? TimeInterval, 300)
    }

    func test_DW_5_4_chapter_title_takes_precedence_over_book_title() {
        let chapter = PlaybackChapter(id: 0, title: "Chapter Three", start: 0, duration: 100)
        let info = NowPlayingInfoBuilder.info(
            book: makeBook(), chapter: chapter, elapsedInPart: 0, partDuration: 100,
            rate: 1.0, isPlaying: true
        )
        XCTAssertEqual(info[MPMediaItemPropertyTitle] as? String, "Chapter Three")
        XCTAssertEqual(info[MPMediaItemPropertyAlbumTitle] as? String, "Test Book", "the book title stays available as the album")
    }

    func test_DW_5_4_paused_playback_reports_zero_rate_but_keeps_the_default_rate_separately() {
        let info = NowPlayingInfoBuilder.info(
            book: makeBook(), chapter: nil, elapsedInPart: 0, partDuration: 100,
            rate: 1.5, isPlaying: false
        )
        XCTAssertEqual(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 0, "a paused item must report rate 0 or the lock screen shows a moving scrubber")
        XCTAssertEqual(info[MPNowPlayingInfoPropertyDefaultPlaybackRate] as? Double, 1.5)
    }

    func test_no_author_omits_the_artist_key() {
        let info = NowPlayingInfoBuilder.info(
            book: makeBook(author: nil), chapter: nil, elapsedInPart: 0, partDuration: 100,
            rate: 1.0, isPlaying: true
        )
        XCTAssertNil(info[MPMediaItemPropertyArtist])
    }
}

import Foundation
import MediaPlayer
import SimpleScribeCore
#if canImport(UIKit)
import UIKit
#endif

/// Builds the `MPNowPlayingInfoCenter` payload for the currently loaded book. Split out as a
/// pure function (book/chapter/timing in, dictionary out) so the payload *shape* is unit-
/// testable without touching the real `MPNowPlayingInfoCenter` singleton (DW-5.4).
enum NowPlayingInfoBuilder {
    static func info(
        book: Book,
        chapter: PlaybackChapter?,
        elapsedInPart: TimeInterval,
        partDuration: TimeInterval,
        rate: Double,
        isPlaying: Bool
    ) -> [String: Any] {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: chapter?.title ?? book.title,
            MPMediaItemPropertyAlbumTitle: book.title,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsedInPart,
            MPMediaItemPropertyPlaybackDuration: partDuration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? rate : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: rate,
        ]
        if let author = book.author {
            info[MPMediaItemPropertyArtist] = author
        }
        #if canImport(UIKit)
        if let data = book.coverData, let image = UIImage(data: data) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        #endif
        return info
    }
}

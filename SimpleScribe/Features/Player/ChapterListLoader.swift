import AVFoundation
import Foundation

/// Reads chapter markers from a single-file audiobook asset, falling back to one chapter
/// spanning the whole file when the asset has no chapter metadata (plan edge case, and the
/// plan's own named fallback for its MEDIUM-confidence assumption "m4b chapter metadata
/// readable via AVAsset"). Split into an AVAsset-reading half (`load(from:)`, needs a real
/// asset) and a pure mapping half (`chapters(from:totalDuration:)`) so the has-chapters
/// branch is unit-testable with synthetic input even though no chaptered fixture exists.
enum ChapterListLoader {
    static func load(from asset: AVAsset) async -> [PlaybackChapter] {
        let rawDuration = (try? await asset.load(.duration))?.seconds ?? 0
        let duration = rawDuration.isFinite ? rawDuration : 0

        guard let locale = (try? await asset.load(.availableChapterLocales))?.first else {
            return fallback(duration: duration)
        }

        let groups = (try? await asset.loadChapterMetadataGroups(
            bestMatchingPreferredLanguages: [locale.identifier]
        )) ?? []

        var raw: [(title: String, start: TimeInterval, duration: TimeInterval)] = []
        for group in groups {
            let title = await Self.title(of: group) ?? "Chapter \(raw.count + 1)"
            let start = group.timeRange.start.seconds
            let chapterDuration = group.timeRange.duration.seconds
            guard start.isFinite, chapterDuration.isFinite else { continue }
            raw.append((title: title, start: start, duration: chapterDuration))
        }

        return chapters(from: raw, totalDuration: duration)
    }

    /// Pure mapping from raw (title, start, duration) tuples to `PlaybackChapter`s, or the
    /// single-chapter fallback when `raw` is empty. Exposed separately so tests can prove
    /// the has-chapters path without a real chaptered asset.
    static func chapters(
        from raw: [(title: String, start: TimeInterval, duration: TimeInterval)],
        totalDuration: TimeInterval
    ) -> [PlaybackChapter] {
        guard !raw.isEmpty else { return fallback(duration: totalDuration) }
        return raw.enumerated().map { index, entry in
            PlaybackChapter(id: index, title: entry.title, start: entry.start, duration: entry.duration)
        }
    }

    static func fallback(duration: TimeInterval) -> [PlaybackChapter] {
        [PlaybackChapter(id: 0, title: "Full Book", start: 0, duration: max(duration, 0))]
    }

    private static func title(of group: AVTimedMetadataGroup) async -> String? {
        for item in group.items where item.commonKey == .commonKeyTitle {
            if let value = try? await item.load(.stringValue) {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return nil
    }
}

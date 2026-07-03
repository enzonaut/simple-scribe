import AVFoundation
import Foundation

/// Extracts title/artist/artwork from a single audio file (m4a/m4b/mp3), and orders the
/// files of a folder-of-mp3s into one audiobook's parts. AVFoundation only -- first-party,
/// handles both containers the plan supports (MPEG-4 audio and mp3/ID3).
enum AudioMetadataExtractor {
    /// One file's resolved position within a (possibly single-file) audiobook.
    struct OrderedPart {
        let url: URL
        let trackNumber: Int?
    }

    /// Validates and reads metadata for a single audio file. Used for m4a/m4b imports
    /// directly, and for each part of a folder import.
    static func extract(from url: URL) async throws -> ImportedMetadata {
        let asset = AVURLAsset(url: url)
        do {
            _ = try await asset.load(.duration) // forces the asset to actually parse
        } catch {
            throw ImportError.corruptFile(reason: "not a readable audio file")
        }

        if let protected = try? await asset.load(.hasProtectedContent), protected {
            throw ImportError.drmProtected
        }

        let common = try? await asset.load(.commonMetadata)
        var title: String?
        var author: String?
        var coverData: Data?
        for item in common ?? [] {
            switch item.commonKey {
            case .commonKeyTitle:
                title = (try? await item.load(.stringValue))?.nonBlankTrimmed
            case .commonKeyArtist, .commonKeyAuthor:
                if author == nil {
                    author = (try? await item.load(.stringValue))?.nonBlankTrimmed
                }
            case .commonKeyArtwork:
                if coverData == nil {
                    coverData = try? await item.load(.dataValue)
                }
            default:
                break
            }
        }
        return ImportedMetadata(title: title, author: author, coverData: coverData)
    }

    /// The ID3 track number for `url`, if any (e.g. "3" or "3/12" -> 3). Returns nil for
    /// non-ID3 audio (m4a/m4b) or files without a track-number tag.
    static func id3TrackNumber(of url: URL) async -> Int? {
        let asset = AVURLAsset(url: url)
        guard let formats = try? await asset.load(.availableMetadataFormats),
              formats.contains(.id3Metadata) else { return nil }
        guard let items = try? await asset.loadMetadata(for: .id3Metadata) else { return nil }
        for item in items where item.identifier == .id3MetadataTrackNumber {
            if let raw = try? await item.load(.stringValue) {
                let digits = raw.prefix { $0.isNumber }
                if let n = Int(digits) { return n }
            }
        }
        return nil
    }

    /// Scans a folder for supported audio files (mp3/m4a/m4b, sniffed by content, not
    /// extension) and returns them ordered by track number first, then filename --
    /// exactly the plan's edge case ("mp3 part ordering by track number, then filename").
    /// Throws `.folderHasNoSupportedAudio` if nothing in the folder is readable audio.
    static func scanFolder(_ folderURL: URL) async throws -> [OrderedPart] {
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []

        var parts: [OrderedPart] = []
        for entry in entries.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard let kind = try? FileKindSniffer.sniff(entry), kind == .audioFile else { continue }
            let track = await id3TrackNumber(of: entry)
            parts.append(OrderedPart(url: entry, trackNumber: track))
        }

        guard !parts.isEmpty else {
            throw ImportError.folderHasNoSupportedAudio
        }

        return parts.sorted { lhs, rhs in
            switch (lhs.trackNumber, rhs.trackNumber) {
            case let (l?, r?) where l != r:
                return l < r
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            default:
                return lhs.url.lastPathComponent.localizedStandardCompare(rhs.url.lastPathComponent) == .orderedAscending
            }
        }
    }
}

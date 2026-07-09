import Foundation

/// The kind of importable content sniffed from a URL's actual bytes/structure, never
/// from its file extension -- the plan's "type sniffed" barricade requirement. A
/// directory is always an `.audioFolder` candidate; its contents are validated later by
/// `AudioMetadataExtractor.scanFolder`.
enum DetectedKind: Equatable {
    case pdf
    case epub
    case audioFile
    case audioFolder
}

enum FileKindSniffer {
    /// Reads just enough of `url` to identify its kind, or throws `.unsupportedType` /
    /// `.emptyFile`. This is the barricade: everything downstream assumes the kind it was
    /// told is what the bytes actually are.
    static func sniff(_ url: URL) throws -> DetectedKind {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            throw ImportError.ioFailure(reason: "file not found")
        }
        if isDirectory.boolValue {
            return .audioFolder
        }

        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? -1
        guard size != 0 else { throw ImportError.emptyFile }

        guard let handle = try? FileHandle(forReadingFrom: url) else {
            throw ImportError.ioFailure(reason: "could not open file")
        }
        defer { try? handle.close() }
        let header = (try? handle.read(upToCount: 16)) ?? Data()
        guard !header.isEmpty else { throw ImportError.emptyFile }

        if header.starts(with: Array("%PDF-".utf8)) {
            return .pdf
        }
        if header.starts(with: [0x50, 0x4B, 0x03, 0x04])
            || header.starts(with: [0x50, 0x4B, 0x05, 0x06])
            || header.starts(with: [0x50, 0x4B, 0x07, 0x08]) {
            return .epub
        }
        if header.count >= 8, header[header.startIndex + 4 ..< header.startIndex + 8].elementsEqual(Array("ftyp".utf8)) {
            return .audioFile
        }
        if header.starts(with: Array("ID3".utf8)) {
            return .audioFile
        }
        if header.count >= 2, header[header.startIndex] == 0xFF, (header[header.startIndex + 1] & 0xE0) == 0xE0 {
            return .audioFile
        }

        throw ImportError.unsupportedType
    }
}

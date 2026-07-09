// Stamps common metadata (title, artist) onto a copy of an AAC/m4a file. `afconvert` can
// transcode WAV->AAC but has no option to write metadata, so this small host-side helper
// does a passthrough AVAssetExportSession with `.metadata` set -- the standard way to
// attach title/artist/artwork to an MPEG-4 container without re-encoding.
//
// Usage: swift stamp-metadata.swift <source.m4a> <dest.m4b> <title> <artist>
import AVFoundation
import Foundation

let args = CommandLine.arguments
guard args.count == 5 else {
    FileHandle.standardError.write("usage: stamp-metadata.swift <src> <dest> <title> <artist>\n".data(using: .utf8)!)
    exit(1)
}
let srcURL = URL(fileURLWithPath: args[1])
let destURL = URL(fileURLWithPath: args[2])
let title = args[3]
let artist = args[4]

try? FileManager.default.removeItem(at: destURL)

let semaphore = DispatchSemaphore(value: 0)
var exportError: Error?

Task {
    let asset = AVURLAsset(url: srcURL)
    guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
        exportError = NSError(domain: "stamp-metadata", code: 1, userInfo: [NSLocalizedDescriptionKey: "could not create export session"])
        semaphore.signal()
        return
    }
    export.outputURL = destURL
    export.outputFileType = .m4a

    func item(_ key: AVMetadataIdentifier, _ value: String) -> AVMetadataItem {
        let m = AVMutableMetadataItem()
        m.identifier = key
        m.value = value as NSString
        m.extendedLanguageTag = "und"
        return m
    }
    export.metadata = [
        item(.commonIdentifierTitle, title),
        item(.commonIdentifierArtist, artist),
    ]

    await export.export()
    if export.status != .completed {
        exportError = export.error ?? NSError(domain: "stamp-metadata", code: 2, userInfo: [NSLocalizedDescriptionKey: "export status: \(export.status.rawValue)"])
    }
    semaphore.signal()
}
semaphore.wait()

if let exportError {
    FileHandle.standardError.write("stamp-metadata failed: \(exportError)\n".data(using: .utf8)!)
    exit(1)
}
print("Stamped metadata into \(destURL.path)")

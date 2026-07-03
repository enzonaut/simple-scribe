import Foundation

/// Encodes/decodes a `PlaybackLocator` to and from the plain `String` `Book.position.locator`
/// stores (DW-5.3: relaunch must resume the right part and offset). Format is deliberately
/// trivial (`"<partIndex>|<offsetSeconds>"`) -- there is no nested structure to justify JSON
/// the way `EPUBLocatorCoding` needs it for a Readium `Locator`.
enum PlaybackLocatorCoding {
    private static let separator: Character = "|"

    static func encode(_ locator: PlaybackLocator) -> String {
        "\(locator.partIndex)\(separator)\(locator.offset)"
    }

    /// Empty or malformed input decodes to `nil`, which callers treat as "start of book" --
    /// covers both "never played before" and a locator format that no longer parses.
    static func decode(_ raw: String) -> PlaybackLocator? {
        let components = raw.split(separator: separator)
        guard components.count == 2,
              let partIndex = Int(components[0]), partIndex >= 0,
              let offset = TimeInterval(components[1]), offset.isFinite, offset >= 0
        else { return nil }
        return PlaybackLocator(partIndex: partIndex, offset: offset)
    }
}

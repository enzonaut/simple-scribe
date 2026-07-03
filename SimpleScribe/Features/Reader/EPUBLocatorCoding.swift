import Foundation
import ReadiumShared

/// Encodes/decodes a Readium `Locator` to and from the plain `String` `Book.position.locator`
/// stores. The position column itself stays engine-opaque to `SimpleScribeCore` (DW-1.4) --
/// this is the one place on the read side that knows a stored EPUB locator is JSON.
enum EPUBLocatorCoding {
    static func encode(_ locator: Locator) -> String {
        (try? locator.jsonString()) ?? ""
    }

    /// Empty or malformed input decodes to `nil`, which the navigator treats as "start of
    /// book" -- covers both "never opened before" and a locator format that no longer parses.
    static func decode(_ raw: String) -> Locator? {
        guard !raw.isEmpty, let json = try? JSONValue(jsonString: raw) else { return nil }
        return try? Locator(json: json)
    }
}

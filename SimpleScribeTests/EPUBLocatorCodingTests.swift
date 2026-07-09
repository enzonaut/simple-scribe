import XCTest
import ReadiumShared
@testable import SimpleScribe

/// DW-4.2: the exact encode/decode pair `EPUBReaderView` uses to turn a Readium `Locator`
/// into the plain `String` `Book.position.locator` stores, and back.
final class EPUBLocatorCodingTests: XCTestCase {
    func test_DW_4_2_locator_round_trips_through_encode_decode() throws {
        let href = try XCTUnwrap(RelativeURL(path: "chapter3.xhtml"))
        let original = Locator(
            href: href,
            mediaType: .xhtml,
            locations: .init(progression: 0.5, totalProgression: 0.42)
        )

        let encoded = EPUBLocatorCoding.encode(original)
        XCTAssertFalse(encoded.isEmpty)

        let decoded = try XCTUnwrap(EPUBLocatorCoding.decode(encoded))
        XCTAssertEqual(decoded.href.string, original.href.string)
        XCTAssertEqual(decoded.locations.totalProgression, 0.42)
    }

    func test_empty_string_decodes_to_nil_boundary() {
        // First open starts at the beginning: an unset locator ("") must decode to nil,
        // which the navigator treats as "start of book."
        XCTAssertNil(EPUBLocatorCoding.decode(""))
    }

    func test_malformed_json_decodes_to_nil_not_a_crash() {
        XCTAssertNil(EPUBLocatorCoding.decode("{not valid json"))
    }
}

import XCTest
@testable import SimpleScribe

/// DW-5.3: relaunch must resume the right part and offset -- `PlaybackLocatorCoding` is the
/// pure codec between that in-memory fact and the `String` `Book.position.locator` stores.
final class PlaybackLocatorCodingTests: XCTestCase {
    func test_DW_5_3_encode_decode_roundtrips() {
        let locator = PlaybackLocator(partIndex: 2, offset: 125.75)
        let encoded = PlaybackLocatorCoding.encode(locator)
        XCTAssertEqual(PlaybackLocatorCoding.decode(encoded), locator)
    }

    func test_DW_5_3_zero_offset_and_part_roundtrips() {
        let locator = PlaybackLocator(partIndex: 0, offset: 0)
        XCTAssertEqual(PlaybackLocatorCoding.decode(PlaybackLocatorCoding.encode(locator)), locator)
    }

    func test_empty_string_decodes_to_nil() {
        XCTAssertNil(PlaybackLocatorCoding.decode(""))
    }

    func test_malformed_string_decodes_to_nil() {
        XCTAssertNil(PlaybackLocatorCoding.decode("not-a-locator"))
        XCTAssertNil(PlaybackLocatorCoding.decode("1"))
        XCTAssertNil(PlaybackLocatorCoding.decode("1|2|3"))
    }

    func test_negative_part_index_decodes_to_nil() {
        XCTAssertNil(PlaybackLocatorCoding.decode("-1|10"))
    }

    func test_negative_offset_decodes_to_nil() {
        XCTAssertNil(PlaybackLocatorCoding.decode("0|-5"))
    }

    func test_non_numeric_components_decode_to_nil() {
        XCTAssertNil(PlaybackLocatorCoding.decode("a|b"))
    }
}

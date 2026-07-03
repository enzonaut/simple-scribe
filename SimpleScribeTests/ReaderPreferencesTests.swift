import XCTest
@testable import SimpleScribe

/// DW-4.3: EPUB font size adjusts (with clamping) and persists across relaunch.
final class ReaderPreferencesTests: XCTestCase {
    private let suiteName = "ReaderPreferencesTests"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    func test_default_font_size_is_100_percent() {
        let prefs = ReaderPreferences(defaults: defaults)
        XCTAssertEqual(prefs.epubFontSize, 1.0)
    }

    func test_DW_4_3_setEPUBFontSize_updates_the_value() {
        let prefs = ReaderPreferences(defaults: defaults)
        prefs.setEPUBFontSize(1.4)
        XCTAssertEqual(prefs.epubFontSize, 1.4, accuracy: 0.0001)
    }

    func test_DW_4_3_font_size_clamps_to_range() {
        let prefs = ReaderPreferences(defaults: defaults)

        prefs.setEPUBFontSize(10.0)
        XCTAssertEqual(prefs.epubFontSize, ReaderPreferences.fontSizeRange.upperBound)

        prefs.setEPUBFontSize(-5.0)
        XCTAssertEqual(prefs.epubFontSize, ReaderPreferences.fontSizeRange.lowerBound)
    }

    func test_DW_4_3_font_size_persists_across_a_fresh_instance() {
        let first = ReaderPreferences(defaults: defaults)
        first.setEPUBFontSize(1.75)

        // A new instance sharing the same UserDefaults suite simulates a relaunch.
        let relaunched = ReaderPreferences(defaults: defaults)
        XCTAssertEqual(relaunched.epubFontSize, 1.75, accuracy: 0.0001)
    }

    func test_a_never_configured_suite_falls_back_to_default_not_zero() {
        // Boundary: UserDefaults.object(forKey:) returning nil must not be misread as 0.0.
        let prefs = ReaderPreferences(defaults: defaults)
        XCTAssertEqual(prefs.epubFontSize, 1.0)
    }
}

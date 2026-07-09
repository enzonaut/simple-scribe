import Foundation
import Observation

/// Global reader preferences (plan's essentials scope: "Font size is a global reader
/// preference, not per-book"). `UserDefaults`-backed so it survives relaunch; `@Observable`
/// so every open EPUB screen picks up a live change immediately -- the same observation
/// style `LibraryViewModel` already uses elsewhere in this codebase.
@Observable
final class ReaderPreferences {
    static let shared = ReaderPreferences()

    static let fontSizeRange: ClosedRange<Double> = 0.5...2.5
    private static let defaultFontSize = 1.0
    private static let fontSizeKey = "reader.epubFontSize"

    private let defaults: UserDefaults

    private(set) var epubFontSize: Double

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.object(forKey: Self.fontSizeKey) as? Double
        epubFontSize = (stored ?? Self.defaultFontSize).clamped(to: Self.fontSizeRange)
    }

    /// Sets the global EPUB font size, clamped to `fontSizeRange`, and persists it.
    func setEPUBFontSize(_ value: Double) {
        epubFontSize = value.clamped(to: Self.fontSizeRange)
        defaults.set(epubFontSize, forKey: Self.fontSizeKey)
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

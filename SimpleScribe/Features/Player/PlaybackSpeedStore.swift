import Foundation
import SimpleScribeCore

/// Per-book playback speed (plan approach note: "speed persists per book, audiobook
/// convention" -- unlike `ReaderPreferences.epubFontSize`, which is global). `UserDefaults`-
/// backed and dependency-injected the same way `ReaderPreferences` is, so relaunch
/// persistence (DW-5.2) is testable without a real app launch.
final class PlaybackSpeedStore {
    static let defaultRate = 1.0
    static let rateRange: ClosedRange<Double> = 0.5...3.0
    private static let keyPrefix = "playback.rate."

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func rate(for book: Book) -> Double {
        let stored = defaults.object(forKey: key(for: book)) as? Double
        return (stored ?? Self.defaultRate).clamped(to: Self.rateRange)
    }

    func setRate(_ rate: Double, for book: Book) {
        defaults.set(rate.clamped(to: Self.rateRange), forKey: key(for: book))
    }

    private func key(for book: Book) -> String {
        Self.keyPrefix + book.id.uuidString
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

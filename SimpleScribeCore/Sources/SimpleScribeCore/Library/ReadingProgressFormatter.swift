import Foundation

/// Formats a book's reading progress (`PositionState.progress`, `0...1`) as a rounded
/// whole-number percentage string for display -- the one source of truth every surface
/// that shows "how far along" a book is (the library cell's progress bar, and the PDF/
/// EPUB/audio toolbars while actually reading) calls into, so the rounding/edge-case
/// rules can never drift between them.
///
/// Edge-case decisions (each deliberate, not an accident of arithmetic):
/// - `progress <= 0` -> `nil` (unstarted; nothing to show -- a book with no progress bar
///   at all shouldn't have a "0%" label next to where the bar would be either).
/// - `0 < progress < 1` -> rounded to the nearest percent, clamped to `1...99`. A sliver of
///   progress (e.g. `0.004`) rounds to 0 by plain arithmetic; showing "0%" would look
///   identical to "unstarted" even though the book has been opened, so any nonzero-but-
///   barely-started progress floors to "1%" instead. Symmetrically, a rounded 100% while
///   `progress` is still `< 1.0` clamps down to "99%" -- the book isn't finished until
///   `progress == 1.0` exactly, so the label never claims otherwise.
/// - `progress >= 1` -> `"100%"`.
public enum ReadingProgressFormatter {
    public static func percentageText(for progress: Double) -> String? {
        guard progress > 0 else { return nil }
        guard progress < 1 else { return "100%" }
        let rounded = Int((progress * 100).rounded())
        let clamped = min(max(rounded, 1), 99)
        return "\(clamped)%"
    }
}

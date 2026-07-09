import SimpleScribeCore
import SwiftUI

/// The reader/player toolbar's principal title (PB-2): the book title with its reading-
/// progress percentage underneath, standing in for a "toolbar subtitle" on this app's
/// iOS 17 minimum (no `navigationSubtitle` API to lean on). One shared view for all three
/// formats -- PDF and EPUB (`Features/Reader`) place it in their own toolbar, and the audio
/// player (`Features/Player`) reuses it the same way it already reuses `BookCoverView` from
/// `Features/Library` -- so the "title + percentage" layout can never drift between them.
/// The percentage text itself always comes from `ReadingProgressFormatter`, the single
/// source of truth for the rounding/edge-case rules (PB-1).
struct ReaderProgressTitle: View {
    let title: String
    let progress: Double

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.headline)
                .lineLimit(1)
            if let percentText = ReadingProgressFormatter.percentageText(for: progress) {
                Text(percentText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .accessibilityIdentifier("ReaderProgressLabel")
            }
        }
    }
}

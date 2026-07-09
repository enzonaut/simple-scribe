import Foundation

/// A book's reading/listening position, kept deliberately engine-opaque.
///
/// - `locator` is an engine-specific string (a PDF page ref, an EPUB locator/CFI, an
///   audio timestamp descriptor, ...). The domain never parses it; it only stores and
///   returns it. This keeps the core free of any rendering-engine knowledge (DW-1.4).
/// - `progress` is a normalized 0...1 fraction the library UI can show without
///   understanding the locator.
public struct PositionState: Codable, Sendable, Equatable {
    public var locator: String
    public var progress: Double

    /// The origin position: no locator, zero progress.
    public static let start = PositionState(locator: "", progress: 0)

    public init(locator: String, progress: Double) {
        self.locator = locator
        self.progress = progress.clamped(to: 0...1)
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

import Foundation

/// The kind of content a `Book` holds. String-backed so SwiftData persists it stably
/// and so the value survives schema/tooling changes. The domain treats every format's
/// reading position as opaque (see `PositionState`); the concrete meaning of a locator
/// is the concern of the format's rendering engine, not the core.
public enum BookFormat: String, Codable, Sendable, CaseIterable {
    case pdf
    case epub
    case audiobook
}

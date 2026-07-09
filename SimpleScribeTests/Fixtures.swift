import Foundation

/// Locates the Phase 2 importer fixtures bundled into the test target (see
/// `Fixtures/make-fixtures.sh` for how they're generated).
enum Fixtures {
    private final class Anchor {}
    static let bundle = Bundle(for: Anchor.self)

    static func url(_ name: String) -> URL {
        guard let found = bundle.url(forResource: name, withExtension: nil) else {
            fatalError("Fixture '\(name)' not found in test bundle \(bundle.bundlePath)")
        }
        return found
    }
}

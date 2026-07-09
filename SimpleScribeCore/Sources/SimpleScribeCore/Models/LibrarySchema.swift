import Foundation
import SwiftData

/// Central definition of the persistence schema and container construction.
/// Keeping this in one place means the app and the tests build identical stores and
/// there is a single source of truth for the model set.
public enum LibrarySchema {
    /// Every persisted model in the library.
    public static var models: [any PersistentModel.Type] {
        [Book.self, BookCollection.self]
    }

    public static var schema: Schema { Schema(models) }

    /// A container backed by the given configuration. Defaults to on-disk storage.
    public static func makeContainer(
        configuration: ModelConfiguration = ModelConfiguration()
    ) throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: [configuration])
    }

    /// An ephemeral, in-memory container for tests and previews.
    public static func makeInMemoryContainer() throws -> ModelContainer {
        try makeContainer(
            configuration: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}

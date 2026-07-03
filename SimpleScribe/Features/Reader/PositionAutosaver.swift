import Foundation
import SimpleScribeCore

/// Debounces frequent position updates (page turns, EPUB scroll ticks) into a single
/// `LibraryStore.updatePosition` call ~600ms after the last change, so a crash mid-session
/// loses at most a fraction of a second of navigation (plan constraint: persist on change,
/// not only on close) without hammering SwiftData on every scroll event. `flush` bypasses
/// the debounce for the moments a wait would be wrong: leaving the screen or backgrounding.
@MainActor
final class PositionAutosaver {
    private let book: Book
    private let store: LibraryStore
    private let debounce: Duration
    private var pendingTask: Task<Void, Never>?

    init(book: Book, store: LibraryStore, debounce: Duration = .milliseconds(600)) {
        self.book = book
        self.store = store
        self.debounce = debounce
    }

    /// Schedules `position` to be persisted after the debounce window. A later call before
    /// it fires supersedes this one -- only the most recent position is ever written.
    func schedule(_ position: PositionState) {
        pendingTask?.cancel()
        pendingTask = Task { [debounce, store, book] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            try? store.updatePosition(position, for: book)
        }
    }

    /// Persists `position` immediately, cancelling any pending debounced write.
    func flush(_ position: PositionState) {
        pendingTask?.cancel()
        pendingTask = nil
        try? store.updatePosition(position, for: book)
    }
}

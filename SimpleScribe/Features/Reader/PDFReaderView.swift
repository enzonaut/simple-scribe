import PDFKit
import SimpleScribeCore
import SwiftUI

/// PDF reading screen (DW-4.1): `PDFView` wrapped for SwiftUI with swipe-through-pages
/// navigation, resuming the stored page on open and persisting the current page (debounced)
/// as the user turns pages.
struct PDFReaderView: View {
    let book: Book
    let store: LibraryStore

    @State private var autosaver: PositionAutosaver
    @State private var loadState: LoadState = .loading
    @State private var lastKnownPosition: PositionState
    @Environment(\.scenePhase) private var scenePhase

    private enum LoadState {
        case loading
        case ready(PDFDocument)
        case failed(ReaderLoadError)
    }

    init(book: Book, store: LibraryStore) {
        self.book = book
        self.store = store
        _autosaver = State(initialValue: PositionAutosaver(book: book, store: store))
        _lastKnownPosition = State(initialValue: book.position)
    }

    var body: some View {
        Group {
            switch loadState {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let error):
                ReaderErrorView(title: book.title, error: error)
            case .ready(let document):
                PDFKitPageView(
                    document: document,
                    initialPageIndex: startPageIndex(pageCount: document.pageCount),
                    onPageChange: handlePageChange
                )
                .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        // PB-2: the reading-progress percentage stays visible while reading, not just in
        // the library grid. A principal toolbar item (title + percentage caption
        // underneath) reads as a "toolbar subtitle" without depending on the
        // `navigationSubtitle` API this app's iOS 17 minimum can't assume is available.
        .toolbar {
            ToolbarItem(placement: .principal) {
                ReaderProgressTitle(title: book.title, progress: lastKnownPosition.progress)
            }
        }
        .task {
            switch PDFBookLoader.load(book) {
            case .success(let document): loadState = .ready(document)
            case .failure(let error): loadState = .failed(error)
            }
        }
        .onDisappear { autosaver.flush(lastKnownPosition) }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active { autosaver.flush(lastKnownPosition) }
        }
    }

    private func handlePageChange(pageIndex: Int, pageCount: Int) {
        let position = PositionState(locator: "\(pageIndex)", progress: progress(pageIndex: pageIndex, pageCount: pageCount))
        lastKnownPosition = position
        autosaver.schedule(position)
    }

    /// First open starts at the beginning (boundary case): an empty/out-of-range stored
    /// locator falls back to page 0 rather than crashing on an invalid index.
    private func startPageIndex(pageCount: Int) -> Int {
        guard let stored = Int(book.position.locator), stored >= 0, stored < pageCount else { return 0 }
        return stored
    }

    private func progress(pageIndex: Int, pageCount: Int) -> Double {
        guard pageCount > 0 else { return 0 }
        return Double(pageIndex + 1) / Double(pageCount)
    }
}

/// Bridges `PDFKit.PDFView` into SwiftUI: single-page swipe navigation, reporting every
/// page change back to the SwiftUI layer for position autosave.
private struct PDFKitPageView: UIViewRepresentable {
    let document: PDFDocument
    let initialPageIndex: Int
    let onPageChange: (_ pageIndex: Int, _ pageCount: Int) -> Void

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePage
        view.usePageViewController(true)
        view.document = document
        if let page = document.page(at: initialPageIndex) {
            view.go(to: page)
        }
        context.coordinator.observe(view)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPageChange: onPageChange) }

    final class Coordinator: NSObject {
        private let onPageChange: (Int, Int) -> Void
        private var observer: NSObjectProtocol?

        init(onPageChange: @escaping (Int, Int) -> Void) {
            self.onPageChange = onPageChange
        }

        func observe(_ view: PDFView) {
            observer = NotificationCenter.default.addObserver(
                forName: .PDFViewPageChanged, object: view, queue: .main
            ) { [weak self, weak view] _ in
                guard let self, let view, let document = view.document, let page = view.currentPage else { return }
                self.onPageChange(document.index(for: page), document.pageCount)
            }
        }

        deinit {
            if let observer {
                NotificationCenter.default.removeObserver(observer)
            }
        }
    }
}

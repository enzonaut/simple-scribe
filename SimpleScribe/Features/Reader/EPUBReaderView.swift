import ReadiumNavigator
import ReadiumShared
import SimpleScribeCore
import SwiftUI

/// EPUB reading screen (DW-4.2/DW-4.3): Readium's `EPUBNavigatorViewController` wrapped
/// for SwiftUI, resuming the stored locator on open, persisting the current locator
/// (debounced) as the user reads, and exposing the global EPUB font-size preference.
struct EPUBReaderView: View {
    let book: Book
    let store: LibraryStore

    @State private var autosaver: PositionAutosaver
    @State private var loadState: LoadState = .loading
    @State private var lastKnownPosition: PositionState
    @Environment(\.scenePhase) private var scenePhase
    private var preferences = ReaderPreferences.shared

    private enum LoadState {
        case loading
        case ready(Publication)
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
            case .ready(let publication):
                EPUBNavigatorRepresentable(
                    publication: publication,
                    initialLocator: EPUBLocatorCoding.decode(book.position.locator),
                    fontSize: preferences.epubFontSize,
                    onLocationChange: handleLocationChange
                )
                .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // PB-2: same principal-item "toolbar subtitle" pattern as PDFReaderView.
            ToolbarItem(placement: .principal) {
                ReaderProgressTitle(title: book.title, progress: lastKnownPosition.progress)
            }
            if case .ready = loadState {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button {
                        preferences.setEPUBFontSize(preferences.epubFontSize - 0.1)
                    } label: {
                        Image(systemName: "textformat.size.smaller")
                    }
                    .accessibilityIdentifier("EPUBFontSizeSmaller")
                    Text("\(Int(preferences.epubFontSize * 100))%")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .accessibilityIdentifier("EPUBFontSizeLabel")
                    Button {
                        preferences.setEPUBFontSize(preferences.epubFontSize + 0.1)
                    } label: {
                        Image(systemName: "textformat.size.larger")
                    }
                    .accessibilityIdentifier("EPUBFontSizeLarger")
                }
            }
        }
        .task {
            switch await EPUBBookLoader.load(book) {
            case .success(let publication): loadState = .ready(publication)
            case .failure(let error): loadState = .failed(error)
            }
        }
        .onDisappear { autosaver.flush(lastKnownPosition) }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active { autosaver.flush(lastKnownPosition) }
        }
    }

    private func handleLocationChange(_ locator: Locator) {
        let progress = locator.locations.totalProgression ?? lastKnownPosition.progress
        let position = PositionState(locator: EPUBLocatorCoding.encode(locator), progress: progress)
        lastKnownPosition = position
        autosaver.schedule(position)
    }
}

/// Bridges Readium's `EPUBNavigatorViewController` into SwiftUI, following the exact
/// `AssetRetriever` -> `PublicationOpener` -> navigator shape the Phase 1 spike proved.
private struct EPUBNavigatorRepresentable: UIViewControllerRepresentable {
    let publication: Publication
    let initialLocator: Locator?
    let fontSize: Double
    let onLocationChange: (Locator) -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        do {
            let navigator = try EPUBNavigatorViewController(
                publication: publication,
                initialLocation: initialLocator,
                config: .init(preferences: EPUBPreferences(fontSize: fontSize))
            )
            navigator.delegate = context.coordinator
            context.coordinator.lastAppliedFontSize = fontSize
            return navigator
        } catch {
            return failureViewController(message: "Navigator init failed: \(error)")
        }
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        guard let navigator = uiViewController as? EPUBNavigatorViewController,
              context.coordinator.lastAppliedFontSize != fontSize else { return }
        context.coordinator.lastAppliedFontSize = fontSize
        navigator.submitPreferences(EPUBPreferences(fontSize: fontSize))
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onLocationChange: onLocationChange)
    }

    private func failureViewController(message: String) -> UIViewController {
        let host = UIViewController()
        let label = UILabel()
        label.text = message
        label.numberOfLines = 0
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        host.view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: host.view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: host.view.centerYAnchor),
            label.widthAnchor.constraint(lessThanOrEqualTo: host.view.widthAnchor, multiplier: 0.9),
        ])
        return host
    }

    final class Coordinator: NSObject, EPUBNavigatorDelegate {
        let onLocationChange: (Locator) -> Void
        var lastAppliedFontSize: Double?

        init(onLocationChange: @escaping (Locator) -> Void) {
            self.onLocationChange = onLocationChange
        }

        func navigator(_ navigator: Navigator, locationDidChange locator: Locator) {
            onLocationChange(locator)
        }

        func navigator(_ navigator: Navigator, presentError error: NavigatorError) {}
    }
}

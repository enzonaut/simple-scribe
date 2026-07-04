import SimpleScribeCore
import SwiftUI
import UniformTypeIdentifiers

/// The detail column: search + active filters + the adaptive book grid + import. Grid
/// tiles get wider (not just more numerous) on a regular-width canvas so iPad gets a
/// deliberately different layout rather than a scaled-up phone screen (plan constraint).
///
/// Reused by both tabs (PB-3): `tab` picks which format scope's book list/empty-state copy
/// to show, and `filterState` is *that tab's own* chip/search state (bound by `LibraryView`
/// to `viewModel.booksFilterState`/`audioFilterState`) -- this view itself stays tab-scope-
/// agnostic beyond reading those two inputs.
struct BookGridView: View {
    let viewModel: LibraryViewModel
    let tab: LibraryTab
    @Binding var filterState: LibraryFilterState

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// One enum + ONE `.fileImporter`: SwiftUI silently drops a second `.fileImporter` on
    /// the same view chain (Phase 2 gotcha, re-confirmed here).
    private enum PickerMode: Identifiable {
        case files
        case folder
        var id: Self { self }
    }
    @State private var pickerMode: PickerMode?

    private static let importableContentTypes: [UTType] = [
        .pdf,
        UTType(filenameExtension: "epub"),
        UTType(filenameExtension: "m4a"),
        UTType(filenameExtension: "m4b"),
        UTType(filenameExtension: "mp3"),
    ].compactMap { $0 }

    private var tileWidth: CGFloat { horizontalSizeClass == .regular ? 180 : 140 }

    var body: some View {
        VStack(spacing: 0) {
            ImportStatusBanner(
                isImporting: viewModel.isImporting,
                report: viewModel.lastImportReport,
                currentTab: tab,
                onDismiss: { viewModel.dismissImportReport() }
            )
            ActiveFiltersBar(collections: viewModel.collections, filterState: $filterState)

            if viewModel.isLibraryEmpty(for: tab) {
                EmptyStateView(kind: .firstRun, tab: tab, onImport: { pickerMode = .files })
            } else if viewModel.isZeroMatch(for: tab) {
                EmptyStateView(kind: .zeroMatch, tab: tab, onClearFilters: { filterState.clear() })
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth, maximum: tileWidth * 1.4), spacing: 16)], spacing: 20) {
                        // Explicit `id: \.id` rather than relying on `Book`'s SwiftData-
                        // synthesized `Identifiable` conformance (which identifies by
                        // `PersistentIdentifier`, not our own stable `UUID`) -- a more
                        // predictable, content-based identity for diffing regardless of
                        // how the model instance was fetched.
                        ForEach(viewModel.filteredBooks(for: tab), id: \.id) { book in
                            BookCell(book: book, viewModel: viewModel)
                        }
                    }
                    .padding()
                }
                // `.searchable` renders as a floating pill anchored near the bottom edge
                // (not pinned in the nav bar), with no content inset of its own -- without
                // this, the last row's title/author captions sit behind it. Bottom content
                // margin, not just trailing padding on the grid, so it applies to the
                // ScrollView's own inset (and thus scrolls-past-content correctly) rather
                // than just adding blank space inside the grid.
                .contentMargins(.bottom, 96, for: .scrollContent)
            }
        }
        .navigationTitle(tab.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $filterState.search, prompt: tab.searchPrompt)
        .toolbar {
            // No custom "show sidebar" button here: in compact width, NavigationSplitView
            // already renders an automatic back control labeled with the sidebar's own
            // title ("Library") that switches `preferredCompactColumn` back to
            // `.sidebar` for free -- a second, custom button doing the same thing would
            // be a redundant control (Nielsen #8, aesthetic and minimalist design).
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Import Files\u{2026}") { pickerMode = .files }
                    Button("Import Folder (mp3s)\u{2026}") { pickerMode = .folder }
                } label: {
                    if viewModel.isImporting {
                        ProgressView()
                    } else {
                        Label("Import", systemImage: "square.and.arrow.down")
                    }
                }
                .disabled(viewModel.isImporting)
            }
        }
        .fileImporter(
            isPresented: Binding(
                get: { pickerMode != nil },
                set: { if !$0 { pickerMode = nil } }
            ),
            allowedContentTypes: pickerMode == .folder ? [.folder] : Self.importableContentTypes,
            allowsMultipleSelection: pickerMode != .folder
        ) { result in
            handlePickerResult(result)
        }
        .alert(
            "Something Went Wrong",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private func handlePickerResult(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        Task { await viewModel.importFiles(urls) }
    }
}

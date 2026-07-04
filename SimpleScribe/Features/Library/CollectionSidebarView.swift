import SimpleScribeCore
import SwiftUI

/// The sidebar: "All Books" plus every collection as a filter row (tap toggles include
/// on/off, CF-1; long-press/context menu reaches the separate "Hide these books"/"Show
/// again" exclude action, CF-2), with create/rename/delete (DW-3.2). Shown permanently
/// alongside the grid on iPad, reachable via a toolbar toggle on iPhone (`LibraryView`'s
/// `preferredCompactColumn`).
///
/// Reused by both tabs (PB-3): the collections *list* (`viewModel.collections`) is shared
/// data either way, but which chip states light up is `filterState` -- that tab's own
/// `LibraryFilterState`, bound in by `LibraryView`.
struct CollectionSidebarView: View {
    var viewModel: LibraryViewModel
    let tab: LibraryTab
    @Binding var filterState: LibraryFilterState
    @Binding var preferredCompactColumn: NavigationSplitViewColumn
    /// Whole-window size class, computed once by `LibraryView` -- not read locally here,
    /// because the sidebar *column* itself is narrow even on a regular-width iPad
    /// showing both columns at once, which would otherwise make this button appear where
    /// it isn't needed (the grid is already visible right next to it).
    let isCompactDevice: Bool

    @State private var showingNewCollectionAlert = false
    @State private var newCollectionName = ""
    @State private var renamingCollection: BookCollection?
    @State private var renameText = ""
    @State private var deletingCollection: BookCollection?

    var body: some View {
        List {
            Section {
                Button {
                    filterState.clearCollections()
                    preferredCompactColumn = .detail // on iPhone, picking a scope returns to the grid
                } label: {
                    HStack {
                        Text(tab == .audio ? "All Audiobooks" : "All Books")
                        Spacer()
                        if filterState.perCollection.isEmpty {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                        }
                    }
                }
                .foregroundStyle(.primary)
            }

            Section("Collections") {
                if viewModel.collections.isEmpty {
                    Text("No collections yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.collections) { collection in
                        collectionRow(collection)
                    }
                }
            }
        }
        .navigationTitle(tab.title)
        .toolbar {
            if isCompactDevice {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        preferredCompactColumn = .detail
                    } label: {
                        Label(tab.title, systemImage: tab.systemImage)
                    }
                    .accessibilityIdentifier("ReturnToGridButton")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    newCollectionName = ""
                    showingNewCollectionAlert = true
                } label: {
                    Label("New Collection", systemImage: "plus")
                }
            }
        }
        .alert("New Collection", isPresented: $showingNewCollectionAlert) {
            TextField("Name", text: $newCollectionName)
            Button("Create") { viewModel.createCollection(name: newCollectionName) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename Collection", isPresented: renameBinding) {
            TextField("Name", text: $renameText)
            Button("Rename") {
                if let collection = renamingCollection {
                    viewModel.renameCollection(collection, to: renameText)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        // `.alert`, not `.confirmationDialog` -- see the matching note in `BookCell`:
        // triggered from this row's `.contextMenu`, a confirmationDialog here rendered
        // as a cell-anchored popover with its Cancel button silently dropped by iOS.
        // `.alert` always presents as a centered, non-anchored modal, so Cancel stays.
        .alert(
            deletingCollection.map { "Delete \u{201C}\($0.name)\u{201D}?" } ?? "Delete collection?",
            isPresented: deleteBinding
        ) {
            Button("Delete", role: .destructive) {
                if let collection = deletingCollection {
                    viewModel.deleteCollection(collection)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can't be undone. Books stay in your library; only this tag goes away.")
        }
    }

    private func collectionRow(_ collection: BookCollection) -> some View {
        let state = filterState.state(for: collection.id)
        return Button {
            // CF-1/CF-2: a plain tap only ever toggles include on/off, or clears an
            // existing exclusion -- it never produces the excluded state itself.
            filterState.toggleInclude(collection.id)
        } label: {
            HStack {
                Text(collection.name)
                Spacer()
                stateIcon(for: state)
            }
        }
        .foregroundStyle(.primary)
        .accessibilityIdentifier("CollectionRow_\(collection.name)")
        .contextMenu {
            Button {
                renameText = collection.name
                renamingCollection = collection
            } label: {
                Label("Rename\u{2026}", systemImage: "pencil")
            }
            // CF-2: exclusion's only entry point -- explicit and discoverable here, never
            // reachable from a plain tap. Label flips to "Show Again" once excluded, and
            // selecting it then clears the exclusion (same one-tap-back-to-neutral CF-2
            // guarantees as tapping the row itself).
            Button {
                filterState.toggleExclude(collection.id)
            } label: {
                if state == .exclude {
                    Label("Show Again", systemImage: "eye")
                } else {
                    Label("Hide These Books", systemImage: "eye.slash")
                }
            }
            Button(role: .destructive) {
                deletingCollection = collection
            } label: {
                Label("Delete\u{2026}", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func stateIcon(for state: CollectionFilterState) -> some View {
        switch state {
        case .none:
            EmptyView()
        case .include:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
        case .exclude:
            Image(systemName: "nosign").foregroundStyle(.red)
        }
    }

    private var renameBinding: Binding<Bool> {
        Binding(get: { renamingCollection != nil }, set: { if !$0 { renamingCollection = nil } })
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { deletingCollection != nil }, set: { if !$0 { deletingCollection = nil } })
    }
}

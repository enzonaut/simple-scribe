import SimpleScribeCore
import SwiftUI

/// The sidebar: "All Books" plus every collection as a tri-state filter row (tap cycles
/// none -> include -> exclude -> none, DW-3.3), with create/rename/delete (DW-3.2). Shown
/// permanently alongside the grid on iPad, reachable via a toolbar toggle on iPhone
/// (`LibraryView`'s `preferredCompactColumn`).
struct CollectionSidebarView: View {
    var viewModel: LibraryViewModel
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
                    viewModel.filterState.clearCollections()
                    preferredCompactColumn = .detail // on iPhone, picking a scope returns to the grid
                } label: {
                    HStack {
                        Text("All Books")
                        Spacer()
                        if viewModel.filterState.perCollection.isEmpty {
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
        .navigationTitle("Library")
        .toolbar {
            if isCompactDevice {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        preferredCompactColumn = .detail
                    } label: {
                        Label("Books", systemImage: "books.vertical")
                    }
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
        let state = viewModel.filterState.state(for: collection.id)
        return Button {
            viewModel.filterState.cycle(collection.id)
        } label: {
            HStack {
                Text(collection.name)
                Spacer()
                stateIcon(for: state)
            }
        }
        .foregroundStyle(.primary)
        .contextMenu {
            Button {
                renameText = collection.name
                renamingCollection = collection
            } label: {
                Label("Rename\u{2026}", systemImage: "pencil")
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

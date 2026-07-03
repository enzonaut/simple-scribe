import SimpleScribeCore
import SwiftUI

/// Sheet for assigning one book to multiple collections at once (DW-3.2). A plain
/// checklist -- toggling a row calls straight through to `LibraryViewModel.addBook`/
/// `removeBook`, so membership changes apply immediately rather than needing a separate
/// "Save" step (fewer states to hold, fewer ways to lose a change).
struct CollectionMembershipView: View {
    let book: Book
    var viewModel: LibraryViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if viewModel.collections.isEmpty {
                    Text("No collections yet. Create one from the sidebar first.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.collections) { collection in
                        let isMember = book.collections.contains { $0.id == collection.id }
                        Button {
                            if isMember {
                                viewModel.removeBook(book, from: collection)
                            } else {
                                viewModel.addBook(book, to: collection)
                            }
                        } label: {
                            HStack {
                                Text(collection.name)
                                Spacer()
                                if isMember {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
            .navigationTitle(book.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

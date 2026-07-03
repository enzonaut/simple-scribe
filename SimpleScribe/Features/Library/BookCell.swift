import SimpleScribeCore
import SwiftUI

/// One book in the library grid: cover, title (truncates gracefully), author, and a
/// reading-progress bar. Delete (context menu, DW-3.6) is irreversible so it always asks
/// for confirmation first (plan's rollback note); editing collections opens a sheet
/// (DW-3.2).
struct BookCell: View {
    let book: Book
    var viewModel: LibraryViewModel

    @State private var showingDeleteConfirmation = false
    @State private var showingCollectionSheet = false

    var body: some View {
        NavigationLink(value: book) {
            VStack(alignment: .leading, spacing: 6) {
                BookCoverView(book: book)
                Text(book.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                if let author = book.author {
                    Text(author)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if book.position.progress > 0 {
                    ProgressView(value: book.position.progress)
                        .tint(.accentColor)
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                showingCollectionSheet = true
            } label: {
                Label("Edit Collections\u{2026}", systemImage: "folder.badge.gearshape")
            }
            Button(role: .destructive) {
                showingDeleteConfirmation = true
            } label: {
                Label("Delete Book", systemImage: "trash")
            }
        }
        .confirmationDialog(
            "Delete \u{201C}\(book.title)\u{201D}?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                viewModel.deleteBook(book)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can't be undone. The file will be removed from your library.")
        }
        .sheet(isPresented: $showingCollectionSheet) {
            CollectionMembershipView(book: book, viewModel: viewModel)
        }
    }
}

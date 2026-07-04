import SimpleScribeCore
import SwiftUI

/// One book in the library grid: cover, title (truncates gracefully), author, and a
/// reading-progress bar with its rounded percentage (PB-1; hidden for an unstarted book --
/// see `ReadingProgressFormatter`, the one source of truth every progress display in the
/// app reads from). Delete (context menu, DW-3.6) is irreversible so it always asks
/// for confirmation first (plan's rollback note); editing collections opens a sheet
/// (DW-3.2).
struct BookCell: View {
    let book: Book
    var viewModel: LibraryViewModel

    @State private var showingDeleteConfirmation = false
    @State private var showingCollectionSheet = false

    var body: some View {
        Button {
            viewModel.openBook(book)
        } label: {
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
                if let percentText = ReadingProgressFormatter.percentageText(for: book.position.progress) {
                    HStack(spacing: 6) {
                        ProgressView(value: book.position.progress)
                            .tint(.accentColor)
                        Text(percentText)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .accessibilityIdentifier("BookProgressLabel")
                    }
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
        // `.alert`, not `.confirmationDialog`: triggered from a `.contextMenu` action,
        // a `.confirmationDialog` here was found, live, to render as a popover anchored
        // to the cell (a tailed callout bubble) rather than the usual bottom action
        // sheet -- and iOS auto-omits the Cancel button from a popover-presented
        // confirmation dialog (tap-outside already dismisses it, so the system elides
        // the redundant button), even though the source explicitly adds one. That left
        // a destructive-only popover with no visible non-destructive way out short of
        // tapping outside it. `.alert` always renders as a centered, non-anchored
        // modal regardless of what presented it, so both buttons stay visible.
        .alert(
            "Delete \u{201C}\(book.title)\u{201D}?",
            isPresented: $showingDeleteConfirmation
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

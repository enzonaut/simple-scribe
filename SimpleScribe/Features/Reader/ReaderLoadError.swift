import SwiftUI

/// The two ways a reader screen can fail to show a book (DW-4.4), kept distinct because
/// the right message is different: the container copy is simply gone, or it is present but
/// the engine (PDFKit/Readium) can't parse it. Never a crash either way -- both loaders
/// (`PDFBookLoader`, `EPUBBookLoader`) turn every failure mode into one of these two cases.
enum ReaderLoadError: Error, Equatable {
    case fileMissing
    case unrenderable(reason: String)
}

/// The shared error screen both reader types show on a `ReaderLoadError`, styled to match
/// `EmptyStateView`'s empty/zero-match states elsewhere in the library UI.
struct ReaderErrorView: View {
    let title: String
    let error: ReaderLoadError

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("Can't Open This Book")
                .font(.title3.bold())
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("ReaderErrorState")
    }

    private var message: String {
        switch error {
        case .fileMissing:
            return "The file for this book is missing from your library."
        case .unrenderable(let reason):
            return "This file couldn't be opened (\(reason))."
        }
    }
}

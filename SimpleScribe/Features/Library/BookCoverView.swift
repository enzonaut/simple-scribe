import SimpleScribeCore
import SwiftUI

/// A book's cover: the real artwork when `coverData` decodes, otherwise a deterministic
/// generated placeholder (edge case: missing cover -> generated placeholder). The
/// placeholder's color is derived from the title's hash so the same book always gets the
/// same color, and a format-specific glyph plus initial letter keep placeholders
/// distinguishable from each other in a dense grid (Gestalt: similarity/figure-ground).
struct BookCoverView: View {
    let book: Book

    private static let aspectRatio: CGFloat = 2 / 3 // common paperback/e-reader cover ratio

    var body: some View {
        GeometryReader { geometry in
            Group {
                if let data = book.coverData, let image = Image(data: data) {
                    image.resizable().aspectRatio(contentMode: .fill)
                } else {
                    placeholder
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .aspectRatio(Self.aspectRatio, contentMode: .fit)
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(
                colors: [placeholderColor, placeholderColor.opacity(0.6)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 8) {
                Image(systemName: formatSymbolName)
                    .font(.title)
                Text(initial)
                    .font(.largeTitle.bold())
            }
            .foregroundStyle(.white)
        }
    }

    private var initial: String {
        book.title.trimmingCharacters(in: .whitespacesAndNewlines).first.map(String.init)?.uppercased() ?? "?"
    }

    private var formatSymbolName: String {
        switch book.format {
        case .pdf: return "doc.richtext"
        case .epub: return "book"
        case .audiobook: return "headphones"
        }
    }

    /// A stable pseudo-random color from the title, so a placeholder is always the same
    /// color for the same book across launches (no persisted state needed).
    private var placeholderColor: Color {
        let hue = Double(abs(book.title.hashValue) % 360) / 360
        return Color(hue: hue, saturation: 0.45, brightness: 0.75)
    }
}

#if canImport(UIKit)
import UIKit
private extension Image {
    init?(data: Data) {
        guard let uiImage = UIImage(data: data) else { return nil }
        self.init(uiImage: uiImage)
    }
}
#endif

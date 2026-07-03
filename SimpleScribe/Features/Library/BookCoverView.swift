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
        let hue = Double(Self.stableHash(book.title) % 360) / 360
        return Color(hue: hue, saturation: 0.45, brightness: 0.75)
    }

    /// A deterministic (FNV-1a) hash of `string`, always non-negative. `String.hashValue`
    /// is seeded randomly per process (Swift's documented hash-collision-attack
    /// mitigation), so two runs of the app hash the same title to different values --
    /// this exists specifically so the placeholder color above is actually stable across
    /// launches, not just within one.
    static func stableHash(_ string: String) -> Int {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325 // FNV offset basis
        for scalar in string.unicodeScalars {
            hash ^= UInt64(scalar.value)
            hash = hash &* 0x0000_0100_0000_01B3 // FNV prime
        }
        return Int(hash & 0x7fff_ffff_ffff_ffff) // mask sign bit so the result is never negative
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

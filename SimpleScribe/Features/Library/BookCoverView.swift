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

    // KNOWN ISSUE (not resolved by the fix below): with two or more real (non-
    // placeholder) cover images rendered in the grid at the same time, the *pixels*
    // for those cells were observed, live, on this iOS 26.5 simulator build, to
    // occasionally paint an unclipped, native-size copy of the page past the cell's
    // bounds -- even though that same cell's accessibility frame (queried
    // independently via the accessibility tree) reports the correct, fully-contained
    // bounds, and the underlying cover PNG (verified by pulling it directly out of the
    // persisted store) is itself correctly sized and shaped. `log stream` captured a
    // genuine Core Animation warning at the exact moment this happens: "<CATransformLayer>
    // - changing property presentationModifiers in transform-only layer, will have no
    // effect" -- i.e. something in this SwiftUI/Core Animation version is assigning
    // presentation-layer state (normally used to animate a layer's mask/transform in)
    // onto a layer type that silently ignores it, for some but not all of the
    // simultaneously-appearing cover cells. This was NOT reproducible with a single
    // real cover image alone. None of the following were found to reliably prevent it:
    // `.clipShape` vs `.clipped()`, `.drawingGroup()`, `.compositingGroup()`, an
    // explicit `.id(book.id)`, forcing `ForEach`'s identity via `id: \.id`, disabling
    // animations for the triggering state update via both SwiftUI `Transaction` and
    // raw `CATransaction`, replacing the `if/else` conditional content with a type-
    // erased `AnyView`, and swapping the grid's `.adaptive` columns for fixed
    // `.flexible()` ones. Believed to be a platform rendering bug in this specific SDK
    // rather than an application-level defect; flagging here for whoever hits it next.
    var body: some View {
        // `PDFMetadataExtractor` bakes the exact 2:3 canvas size *and* the rounded-corner
        // mask directly into a real PDF cover's PNG (transparent corners via an
        // alpha-channel clip, page letterboxed rather than cropped) -- so the image below
        // is displayed as-is, `.resizable()` only to match the device's point scale, with
        // no fill/crop/mask asked of this view at runtime. A mismatched-aspect
        // `.aspectRatio(contentMode: .fill)` image was found, live, to leak its overflow
        // *layout size* (not just pixels) into the surrounding LazyVGrid cell; baking the
        // final shape at the source removes the mismatch that caused it -- this part IS
        // fixed and verified (the cell's accessibility frame now matches its siblings
        // exactly). See the KNOWN ISSUE note above for what remains unresolved.
        Group {
            if let data = book.coverData, let image = Image(data: data) {
                image.resizable()
            } else {
                placeholder
            }
        }
        .aspectRatio(Self.aspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        // A hairline border independent of the fix above: a real PDF cover is very
        // often a plain white page, which otherwise has zero visual separation from
        // the grid's own white background -- purely a contrast/legibility concern, not
        // part of the clipping defect this file documents.
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.black.opacity(0.1), lineWidth: 1))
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

import Foundation
import PDFKit
import UIKit

/// Extracts title/author/cover from a PDF using PDFKit only -- first-party, zero added
/// dependencies, per the plan's technology decision.
enum PDFMetadataExtractor {
    static func extract(from url: URL) throws -> ImportedMetadata {
        guard let document = PDFDocument(url: url) else {
            throw ImportError.corruptFile(reason: "not a readable PDF")
        }
        if document.isLocked {
            throw ImportError.drmProtected
        }

        let attributes = document.documentAttributes ?? [:]
        let title = (attributes[PDFDocumentAttribute.titleAttribute] as? String)?.nonBlankTrimmed
        let author = (attributes[PDFDocumentAttribute.authorAttribute] as? String)?.nonBlankTrimmed
        return ImportedMetadata(title: title, author: author, coverData: coverThumbnail(of: document))
    }

    /// The app's cover aspect ratio (`BookCoverView.aspectRatio`): a common
    /// paperback/e-reader 2:3 portrait ratio.
    private static let coverSize = CGSize(width: 400, height: 600)
    /// Matches `BookCoverView`'s `.clipShape(RoundedRectangle(cornerRadius: 8))`.
    private static let cornerRadius: CGFloat = 8

    /// A thumbnail of the first page as the book's cover. PDFs have no dedicated cover
    /// asset, so the first page rendered small is the closest first-party equivalent.
    ///
    /// Most PDF pages are *not* 2:3 (a US Letter page is roughly 17:22, many are square or
    /// landscape), so the raw page thumbnail rarely matches the grid's cover aspect ratio.
    /// Two defects were reproduced live from handing a raw, mismatched-aspect page
    /// thumbnail to a `.aspectRatio(contentMode: .fill)` + `.clipShape` image view:
    ///   1. The overflow's *layout size*, not just its pixels, leaked into the
    ///      surrounding LazyVGrid cell (the cell's accessibility frame reported the
    ///      image's own native square size instead of the 2:3 box, shifting the whole
    ///      cell left).
    ///   2. Independently of (1) -- reproduced even after fixing the aspect ratio -- the
    ///      runtime `.clipShape` mask was found to intermittently not apply on first
    ///      paint for a real bitmap image (a rendering race, not something fixable by
    ///      any SwiftUI modifier ordering tried), leaving the full, unclipped page
    ///      visible past the cell's bounds.
    /// Both are sidestepped by never asking the live view to crop or mask a real cover
    /// image at all: this method bakes the exact target size *and* the rounded-corner
    /// mask into the PNG itself (transparent corners via an alpha-channel clip), so
    /// `BookCoverView` only ever displays an already-correctly-shaped bitmap.
    private static func coverThumbnail(of document: PDFDocument) -> Data? {
        guard let page = document.page(at: 0) else { return nil }
        let pageBounds = page.bounds(for: .mediaBox)
        guard pageBounds.width > 0, pageBounds.height > 0 else { return nil }

        // Render at whatever size *fits inside* `coverSize` while preserving the page's
        // own aspect ratio (PDFKit's `thumbnail(of:for:)` always preserves aspect, never
        // distorts), then letterbox (center, pad with white) rather than crop. A page
        // whose aspect ratio is very different from the target 2:3 (e.g. this fixture's
        // square page, with its Title text already sized to nearly the page's own
        // width) center-*crops* into losing most of its margin and reading as "text
        // filling the whole cell" -- not wrong, exactly, but a needlessly bad-looking
        // result for a mismatch that's already common for real-world PDFs (US Letter,
        // A4, landscape scans). Fitting the whole page and padding instead guarantees
        // the cover always shows the entire page, unclipped, regardless of its aspect.
        let fitScale = min(coverSize.width / pageBounds.width, coverSize.height / pageBounds.height)
        let renderSize = CGSize(width: (pageBounds.width * fitScale).rounded(.down), height: (pageBounds.height * fitScale).rounded(.down))
        let rendered = page.thumbnail(of: renderSize, for: .mediaBox)

        let format = UIGraphicsImageRendererFormat()
        format.opaque = false // needed so the corners outside the rounded-rect clip stay transparent
        // Explicit scale of 1: `.pngData()` bakes only pixel dimensions into the file
        // (PNG has no concept of UIImage's `.scale`), so decoding it back later via
        // `UIImage(data:)` always reconstructs at scale 1 regardless of what scale
        // rendered it. Rendering at the device's scale (e.g. 3x) here would silently
        // triple the *decoded* `.size` (points) from what this method promises.
        format.scale = 1
        let shaped = UIGraphicsImageRenderer(size: coverSize, format: format).image { ctx in
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: coverSize), cornerRadius: cornerRadius).addClip()
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: coverSize))
            let origin = CGPoint(x: (coverSize.width - rendered.size.width) / 2, y: (coverSize.height - rendered.size.height) / 2)
            rendered.draw(at: origin)
        }
        return shaped.pngData()
    }
}

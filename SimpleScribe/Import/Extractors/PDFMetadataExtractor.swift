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

    /// A thumbnail of the first page as the book's cover. PDFs have no dedicated cover
    /// asset, so the first page rendered small is the closest first-party equivalent.
    private static func coverThumbnail(of document: PDFDocument) -> Data? {
        guard let page = document.page(at: 0) else { return nil }
        let thumbnail = page.thumbnail(of: CGSize(width: 400, height: 560), for: .mediaBox)
        return thumbnail.pngData()
    }
}

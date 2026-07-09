import Foundation
import ReadiumShared
import ReadiumStreamer
import UIKit

/// Extracts title/author/cover from an EPUB using the same Readium pipeline the Phase 1
/// spike proved out (`AssetRetriever` -> `PublicationOpener`), per the plan's decision to
/// use Readium for EPUB rather than a hand-rolled OPF parser.
enum EPUBMetadataExtractor {
    static func extract(from url: URL) async throws -> ImportedMetadata {
        guard let fileURL = FileURL(url: url) else {
            throw ImportError.corruptFile(reason: "invalid EPUB path")
        }

        let httpClient = DefaultHTTPClient()
        let assetRetriever = AssetRetriever(httpClient: httpClient)
        let opener = PublicationOpener(
            parser: DefaultPublicationParser(
                httpClient: httpClient,
                assetRetriever: assetRetriever,
                pdfFactory: PDFKitPDFDocumentFactory()
            )
        )

        let asset: Asset
        switch await assetRetriever.retrieve(url: fileURL) {
        case .failure(let error):
            throw ImportError.corruptFile(reason: "\(error)")
        case .success(let value):
            asset = value
        }

        let publication: Publication
        switch await opener.open(asset: asset, allowUserInteraction: false) {
        case .failure(let error):
            throw ImportError.corruptFile(reason: "\(error)")
        case .success(let value):
            publication = value
        }

        // A publication that opened but is restricted means the content protection
        // module for its scheme (LCP/Adept) isn't installed -- an unsupported-DRM file,
        // not a corrupt one. `PublicationOpenError` has no DRM-specific case; this is the
        // documented post-open signal for it.
        if publication.isRestricted {
            throw ImportError.drmProtected
        }

        let title = publication.metadata.title?.nonBlankTrimmed
        let author = publication.metadata.authors.first?.name.nonBlankTrimmed
        return ImportedMetadata(title: title, author: author, coverData: await coverPNGData(of: publication))
    }

    private static func coverPNGData(of publication: Publication) async -> Data? {
        switch await publication.cover() {
        case .success(let image):
            return image?.pngData()
        case .failure:
            return nil
        }
    }
}

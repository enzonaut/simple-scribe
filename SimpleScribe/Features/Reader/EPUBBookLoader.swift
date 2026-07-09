import Foundation
import ReadiumShared
import ReadiumStreamer
import SimpleScribeCore

/// Turns "open this book's EPUB" into a `Result` `EPUBReaderView` can switch on, using the
/// same Readium pipeline (`AssetRetriever` -> `PublicationOpener`) already proven by the
/// Phase 1 spike and used for import-time metadata extraction. Kept as its own type rather
/// than reused from `EPUBMetadataExtractor` -- that type is Phase 2's shipped, tested
/// import-barricade code; this is a different phase's concern (rendering, not metadata) and
/// classifies failures into the reader's own `ReaderLoadError`, not `ImportError`.
enum EPUBBookLoader {
    static func load(_ book: Book) async -> Result<Publication, ReaderLoadError> {
        guard BookFileResolver.exists(book) else {
            return .failure(.fileMissing)
        }
        guard let fileURL = FileURL(url: BookFileResolver.url(for: book)) else {
            return .failure(.unrenderable(reason: "invalid EPUB path"))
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
            return .failure(.unrenderable(reason: "\(error)"))
        case .success(let value):
            asset = value
        }

        switch await opener.open(asset: asset, allowUserInteraction: false) {
        case .failure(let error):
            return .failure(.unrenderable(reason: "\(error)"))
        case .success(let publication):
            if publication.isRestricted {
                return .failure(.unrenderable(reason: "protected content"))
            }
            return .success(publication)
        }
    }
}

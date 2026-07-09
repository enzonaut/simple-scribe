import Foundation
import PDFKit
import SimpleScribeCore

/// Turns "open this book's PDF" into a `Result` `PDFReaderView` can switch on, so the two
/// DW-4.4 failure modes (missing file, unrenderable file) are classified in one place and
/// unit-testable without rendering anything.
enum PDFBookLoader {
    static func load(_ book: Book) -> Result<PDFDocument, ReaderLoadError> {
        guard BookFileResolver.exists(book) else {
            return .failure(.fileMissing)
        }
        guard let document = PDFDocument(url: BookFileResolver.url(for: book)) else {
            return .failure(.unrenderable(reason: "not a readable PDF"))
        }
        return .success(document)
    }
}

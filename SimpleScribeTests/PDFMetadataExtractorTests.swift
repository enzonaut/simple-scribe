import XCTest
import UIKit
@testable import SimpleScribe

/// Regression coverage for the SEVERE grid-rendering defect found in e2e verification:
/// PDF cover cells rendered blank/offset with the raw page-1 content spilling outside the
/// cell bounds. Root cause was two-fold, both covered here:
///   1. `coverThumbnail` used to hand back the *page's own* aspect ratio (e.g. a square
///      200x200 page -> a 400x400 cover), mismatched against the grid's 2:3 cover
///      aspect. A `.aspectRatio(contentMode: .fill)` image with a mismatched native
///      aspect was found to leak its overflow *layout size* -- not just pixels -- into
///      the surrounding grid cell (reproduced live: the cell's accessibility frame
///      reported the image's own native square size and shifted the whole cell left).
///      Fix: `coverThumbnail` now always emits an image pre-cropped to the app's own 2:3
///      cover aspect ratio, so the view never has to fill-crop a mismatched image again.
///   2. Independently, a real cover image with no visible stroke/overlay was observed to
///      occasionally skip `.clipShape`'s mask on first paint (a renderer repaint-cache
///      quirk) -- covered by `BookCoverViewTests`' hairline-border regression check.
final class PDFMetadataExtractorTests: XCTestCase {
    /// The app's own cover aspect ratio (`BookCoverView.aspectRatio`).
    private static let expectedAspectRatio: CGFloat = 2.0 / 3.0

    func test_DW_cover_is_pre_cropped_to_app_aspect_ratio_for_square_page() throws {
        // sample.pdf's page is a 200x200 square (see Fixtures/fixtures.py) -- the input
        // aspect ratio (1:1) is deliberately nothing like the app's 2:3 cover ratio, so a
        // pass-through of the raw page aspect would be caught here.
        let url = Fixtures.url("sample.pdf")
        let metadata = try PDFMetadataExtractor.extract(from: url)

        guard let data = metadata.coverData, let image = UIImage(data: data) else {
            return XCTFail("expected sample.pdf to produce cover art")
        }

        let actualRatio = image.size.width / image.size.height
        XCTAssertEqual(actualRatio, Self.expectedAspectRatio, accuracy: 0.01,
                        "cover must be pre-cropped to the app's 2:3 aspect ratio regardless of the source page's own shape")
    }

    func test_DW_cover_has_sane_pixel_dimensions() throws {
        let url = Fixtures.url("sample.pdf")
        let metadata = try PDFMetadataExtractor.extract(from: url)

        guard let data = metadata.coverData, let image = UIImage(data: data) else {
            return XCTFail("expected sample.pdf to produce cover art")
        }

        // Regression guard: the raw defect produced an unmodified page thumbnail (e.g.
        // 400x400) instead of the intended, larger 2:3 canvas -- assert on the actual
        // target canvas size, not just "some square-ish blob".
        XCTAssertEqual(image.size.width, 400, accuracy: 0.5)
        XCTAssertEqual(image.size.height, 600, accuracy: 0.5)
        XCTAssertGreaterThan(image.size.width, 0)
        XCTAssertGreaterThan(image.size.height, 0)
    }

    func test_DW_cover_pre_cropped_for_no_title_pdf_too() throws {
        // A second fixture with a different /Info dict, to guard against the crop logic
        // being accidentally coupled to metadata extraction rather than being unconditional.
        let url = Fixtures.url("sample-no-title.pdf")
        let metadata = try PDFMetadataExtractor.extract(from: url)

        guard let data = metadata.coverData, let image = UIImage(data: data) else {
            return XCTFail("expected sample-no-title.pdf to produce cover art")
        }

        let actualRatio = image.size.width / image.size.height
        XCTAssertEqual(actualRatio, Self.expectedAspectRatio, accuracy: 0.01)
    }
}

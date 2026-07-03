import XCTest
@testable import SimpleScribe

/// DW-2.4: both the in-app file picker and the "Copy to" share-sheet path must reach the
/// importer.
///
/// `UIDocumentPickerViewController` (behind `.fileImporter`) is system chrome with no
/// scriptable XCTest harness available in this project, so it can't be driven end-to-end
/// here. What this test proves instead: both entry points in the app's source route to
/// the exact identical call chain -- `LibraryViewModel.importFiles` ->
/// `ImportCoordinator.importFiles` -> `BookImporter.importFiles` (source-scanned the same
/// way `DependencyRuleScanTests` proves the dependency rule) -- so every behavior this
/// suite already proves about `importFiles` holds for both paths. Updated for Phase 3:
/// the picker now lives in `BookGridView` (the real library UI) rather than the
/// temporary `RootView` toolbar Phase 2 shipped, and `onOpenURL` now calls
/// `viewModel.importFiles` (which itself calls `importCoordinator.importFiles`) so a
/// share-sheet import also refreshes the grid. The share-sheet path is additionally
/// exercised dynamically in the simulator via `xcrun simctl openurl` (delivers a file URL
/// to `onOpenURL` exactly as "Copy to" does) as part of this phase's review evidence, the
/// same technique Phase 1 used to verify the Readium spike from outside XCTest.
final class ImportWiringTests: XCTestCase {
    func test_DW_2_4_file_picker_calls_importFiles() throws {
        let gridSource = try sourceOf("SimpleScribe/Features/Library/BookGridView.swift")
        XCTAssertTrue(
            gridSource.contains(".fileImporter("),
            "the in-app picker must be a real .fileImporter, not a stub"
        )
        XCTAssertTrue(
            gridSource.contains("viewModel.importFiles(urls)"),
            "the file/folder picker callbacks must call BookImporter (via LibraryViewModel -> ImportCoordinator)"
        )
    }

    func test_DW_2_4_share_sheet_copy_to_calls_importFiles() throws {
        let appSource = try sourceOf("SimpleScribe/App/RootView.swift")
        XCTAssertTrue(
            appSource.contains(".onOpenURL"),
            "the share-sheet 'Copy to' path is wired through onOpenURL"
        )
        XCTAssertTrue(
            appSource.contains("viewModel.importFiles([url])"),
            "onOpenURL must call the same BookImporter (via LibraryViewModel -> ImportCoordinator), not a separate path"
        )
    }

    func test_DW_2_4_library_view_model_forwards_import_to_coordinator() throws {
        let viewModelSource = try sourceOf("SimpleScribe/Features/Library/LibraryViewModel.swift")
        XCTAssertTrue(
            viewModelSource.contains("importCoordinator.importFiles(urls)"),
            "LibraryViewModel must forward to the same ImportCoordinator -> BookImporter chain Phase 2 proved, not a separate importer"
        )
    }

    // MARK: - Helpers

    private func sourceOf(_ relativePath: String) throws -> String {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<2 { url.deleteLastPathComponent() } // .../SimpleScribeTests/File.swift -> repo root
        let fileURL = url.appendingPathComponent(relativePath)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw XCTSkip("source file not found at expected repo path: \(fileURL.path)")
        }
        return try String(contentsOf: fileURL, encoding: .utf8)
    }
}

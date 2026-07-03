import Foundation
import Observation
import os
import SwiftData

/// Import UI state: holds `isImporting` and the last `ImportReport` so a banner can show
/// per-file failure reasons (never swallowing them at the UI layer, matching the
/// importer's own barricade discipline). Introduced in Phase 2 as the minimum viable
/// surface; Phase 3's `LibraryViewModel` is its permanent consumer (DW-3.5).
@MainActor
@Observable
final class ImportCoordinator {
    private static let log = Logger(subsystem: "com.simplescribe.app", category: "import")

    private(set) var isImporting = false
    private(set) var lastReport: ImportReport?

    private let importer: BookImporter

    init(modelContainer: ModelContainer) {
        importer = BookImporter(modelContainer: modelContainer)
    }

    /// Dismisses the last report so the Phase 3 result banner can be tapped away.
    func clearLastReport() {
        lastReport = nil
    }

    func importFiles(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }
        isImporting = true
        defer { isImporting = false }
        let report = await importer.importFiles(urls)
        lastReport = report
        // DW-2.4 evidence hook (same technique as the Phase 1 Readium spike's
        // READIUM_SPIKE_OK log line): lets a simulator "Copy to"/onOpenURL delivery be
        // confirmed from the unified log, without any in-app UI automation.
        Self.log.notice("IMPORT_DONE imported=\(report.imported.count, privacy: .public) failures=\(report.failures.count, privacy: .public)")
    }
}

import Foundation
import Observation
import os
import SwiftData

/// The Phase 2 minimum viable UI state: holds the last `ImportReport` so a banner can
/// show per-file failure reasons (never swallowing them at the UI layer, matching the
/// importer's own barricade discipline). Phase 3 replaces this with the real library UI;
/// until then "a plain import button suffices" per the plan's explicit scope note.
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

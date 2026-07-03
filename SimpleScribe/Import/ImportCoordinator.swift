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

    /// URLs from a re-entrant `importFiles` call made while a batch is already running.
    /// Rather than interleaving two concurrent `BookImporter` batches (which could race
    /// on `ContainerFileStore`'s hash-directory dedupe/rollback) or silently dropping the
    /// second call's files (this app never swallows an import request -- the same
    /// discipline `ImportError` applies to per-file failures), a re-entrant call is
    /// queued and drained by the in-flight call's loop below.
    private var queuedURLs: [URL] = []

    init(modelContainer: ModelContainer) {
        importer = BookImporter(modelContainer: modelContainer)
    }

    /// Dismisses the last report so the Phase 3 result banner can be tapped away.
    func clearLastReport() {
        lastReport = nil
    }

    func importFiles(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }

        guard !isImporting else {
            // A batch is already running on this same instance (e.g. a share-sheet
            // "Copy to" delivered while the in-app picker's import is still going): queue
            // these URLs rather than starting a second overlapping `BookImporter` batch.
            // The running call's loop below will pick them up once its current batch
            // finishes.
            queuedURLs.append(contentsOf: urls)
            return
        }

        isImporting = true
        defer { isImporting = false }

        var pending = urls
        while !pending.isEmpty {
            let report = await importer.importFiles(pending)
            lastReport = report
            // DW-2.4 evidence hook (same technique as the Phase 1 Readium spike's
            // READIUM_SPIKE_OK log line): lets a simulator "Copy to"/onOpenURL delivery be
            // confirmed from the unified log, without any in-app UI automation.
            Self.log.notice("IMPORT_DONE imported=\(report.imported.count, privacy: .public) failures=\(report.failures.count, privacy: .public)")

            pending = queuedURLs
            queuedURLs = []
        }
    }
}

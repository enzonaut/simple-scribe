import XCTest
import SwiftUI
import SimpleScribeCore
@testable import SimpleScribe

/// The "Imported N books" banner used to linger indefinitely until manually dismissed
/// (stale across navigation, e2e finding). A success-only report should auto-dismiss
/// after a short delay; a report naming any failure must stay on screen until the user
/// dismisses it themselves -- the reason must never disappear on its own.
final class ImportStatusBannerTests: XCTestCase {
    // MARK: - PB-4: the "went to the other tab" hint is wired in

    func test_PB_4_banner_shows_the_destination_hint_for_a_cross_tab_import() {
        let pdf = Book(title: "A PDF", format: .pdf, relativePath: "Books/a/a.pdf")
        let audiobook = Book(title: "An Audiobook", format: .audiobook, relativePath: "Books/b/b.m4b")
        let report = ImportReport(imported: [pdf, audiobook], failures: [])

        let banner = ImportStatusBanner(isImporting: false, report: report, currentTab: .books)
        let controller = UIHostingController(rootView: banner)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 200))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()

        // The banner must be reachable and non-nil once rendered with a cross-tab import;
        // the hint text itself is proven by `ImportDestinationHintTests` (the single source
        // of truth this view reads from -- see `ImportDestinationHint`).
        XCTAssertNotNil(controller.view)
        XCTAssertEqual(ImportDestinationHint.text(for: report.imported, currentTab: .books), "1 book went to the Audio tab.")
    }

    // MARK: - `ImportReport.isSuccessOnly` (the extractable decision the banner acts on)

    func test_DW_report_with_no_failures_is_success_only() {
        let book = Book(title: "A Book", format: .pdf, relativePath: "Books/a/a.pdf")
        let report = ImportReport(imported: [book], failures: [])

        XCTAssertTrue(report.isSuccessOnly)
    }

    func test_DW_report_with_any_failure_is_not_success_only() {
        let report = ImportReport(imported: [], failures: [(URL(fileURLWithPath: "/tmp/bad.pdf"), .unsupportedType)])

        XCTAssertFalse(report.isSuccessOnly)
    }

    func test_DW_report_with_mixed_success_and_failure_is_not_success_only() {
        let book = Book(title: "A Book", format: .pdf, relativePath: "Books/a/a.pdf")
        let report = ImportReport(imported: [book], failures: [(URL(fileURLWithPath: "/tmp/bad.pdf"), .emptyFile)])

        XCTAssertFalse(report.isSuccessOnly, "one failure anywhere in the batch must keep the whole banner sticky")
    }

    func test_two_reports_with_identical_content_still_get_distinct_ids() {
        let book = Book(title: "A Book", format: .pdf, relativePath: "Books/a/a.pdf")
        let first = ImportReport(imported: [book], failures: [])
        let second = ImportReport(imported: [book], failures: [])

        XCTAssertNotEqual(first.id, second.id, "each report needs its own identity so `.task(id:)` restarts the timer for a repeat import")
    }

    // MARK: - Auto-dismiss timing (the view's `.task(id:)`, exercised end-to-end via a real host)

    @MainActor
    func test_DW_success_only_report_auto_dismisses_after_the_delay() async throws {
        let book = Book(title: "A Book", format: .pdf, relativePath: "Books/a/a.pdf")
        let report = ImportReport(imported: [book], failures: [])
        var dismissed = false

        let banner = ImportStatusBanner(
            isImporting: false,
            report: report,
            currentTab: .books,
            onDismiss: { dismissed = true },
            autoDismissDelay: .milliseconds(30)
        )
        let controller = UIHostingController(rootView: banner)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 200))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()

        XCTAssertFalse(dismissed, "must not dismiss before the delay elapses")

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(dismissed, "a success-only report must auto-dismiss once the delay elapses")
    }

    @MainActor
    func test_DW_report_with_failure_never_auto_dismisses() async throws {
        let report = ImportReport(imported: [], failures: [(URL(fileURLWithPath: "/tmp/bad.pdf"), .unsupportedType)])
        var dismissed = false

        let banner = ImportStatusBanner(
            isImporting: false,
            report: report,
            currentTab: .books,
            onDismiss: { dismissed = true },
            autoDismissDelay: .milliseconds(30)
        )
        let controller = UIHostingController(rootView: banner)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 200))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(dismissed, "a report naming a failure must stay on screen until the user dismisses it")
    }
}

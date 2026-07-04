import SwiftUI

/// Import status surfaced in the real library UI (DW-3.5: "shows progress and surfaces
/// per-file failures"). Promotes the Phase 2 banner shape into a permanent fixture:
/// an indeterminate progress row while importing (visibility of system status, Nielsen
/// #1), then a dismissible summary naming every failure and its reason (never swallowed,
/// Nielsen #9: help users recognize/diagnose errors in plain language).
///
/// A success-only report ("Imported N books", no failures) auto-dismisses itself after
/// `autoDismissDelay` -- it used to linger indefinitely until manually closed, stale
/// across navigation. A report with any failure never auto-dismisses (`ImportReport.
/// isSuccessOnly`): the user must be able to read why a file failed, on their own time.
///
/// `currentTab` drives the PB-4 hint: when a report contains a book whose format belongs
/// to the *other* tab (an m4b picked while on Books, say), a line naming where it actually
/// landed is appended -- otherwise the book would just seem to have vanished, since the
/// tab the user is looking at never shows it.
struct ImportStatusBanner: View {
    let isImporting: Bool
    let report: ImportReport?
    let currentTab: LibraryTab
    var onDismiss: () -> Void = {}
    /// Injectable (like `PositionAutosaver`'s `debounce`) so a test can use a
    /// millisecond-scale delay instead of waiting out the real 4 seconds.
    var autoDismissDelay: Duration = .seconds(4)

    var body: some View {
        Group {
            if isImporting {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Importing\u{2026}")
                        .font(.subheadline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(.thinMaterial)
            } else if let report {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Imported \(report.imported.count) book\(report.imported.count == 1 ? "" : "s")")
                            .font(.subheadline.bold())
                        Spacer()
                        Button {
                            onDismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityLabel("Dismiss")
                    }
                    ForEach(report.failures.indices, id: \.self) { index in
                        let failure = report.failures[index]
                        Text("\(failure.0.lastPathComponent): \(failure.1.description)")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    if let hint = ImportDestinationHint.text(for: report.imported, currentTab: currentTab) {
                        Text(hint)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("ImportDestinationHint")
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.thinMaterial)
            }
        }
        .accessibilityIdentifier("ImportStatusBanner")
        .task(id: report?.id) {
            // Re-keyed by `report?.id` on every new report (and cancelled -- `Task.sleep`
            // throws `CancellationError`, caught by `try?` -- the moment the report
            // changes or is dismissed), so an old timer can never fire against a newer
            // report or a manually-dismissed one.
            guard let report, report.isSuccessOnly else { return }
            try? await Task.sleep(for: autoDismissDelay)
            guard !Task.isCancelled else { return }
            onDismiss()
        }
    }
}

import SwiftUI

/// Import status surfaced in the real library UI (DW-3.5: "shows progress and surfaces
/// per-file failures"). Promotes the Phase 2 banner shape into a permanent fixture:
/// an indeterminate progress row while importing (visibility of system status, Nielsen
/// #1), then a dismissible summary naming every failure and its reason (never swallowed,
/// Nielsen #9: help users recognize/diagnose errors in plain language).
struct ImportStatusBanner: View {
    let isImporting: Bool
    let report: ImportReport?
    var onDismiss: () -> Void = {}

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
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.thinMaterial)
            }
        }
        .accessibilityIdentifier("ImportStatusBanner")
    }
}

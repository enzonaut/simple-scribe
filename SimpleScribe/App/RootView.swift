import SimpleScribeCore
import SwiftUI
import UniformTypeIdentifiers

/// Placeholder root for Phase 1/2. The real adaptive library surface lands in Phase 3;
/// until then a plain import affordance is enough to prove the importer is wired up
/// (plan's explicit scope note for Phase 2).
///
/// It still hosts the throwaway Phase 1 Readium de-risk spike below the import toolbar.
/// The spike screen is disposable and will be removed once Phase 4 builds the real reader.
struct RootView: View {
    /// Which kind of picker to present. One enum + ONE `.fileImporter` because SwiftUI
    /// silently ignores all but one `.fileImporter` attached to the same view chain --
    /// two separate `isPresented` bindings left the file picker unable to present at all
    /// (caught during DW-2.4 simulator verification).
    private enum PickerMode: Identifiable {
        case files
        case folder
        var id: Self { self }
    }

    @Environment(ImportCoordinator.self) private var importCoordinator
    @State private var pickerMode: PickerMode?

    /// Every format the importer sniffs, by filename extension -- lookups by extension
    /// resolve both system UTIs (pdf/mp3) and our own custom import declaration (m4b).
    private static let importableContentTypes: [UTType] = [
        .pdf,
        UTType(filenameExtension: "epub"),
        UTType(filenameExtension: "m4a"),
        UTType(filenameExtension: "m4b"),
        UTType(filenameExtension: "mp3"),
    ].compactMap { $0 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let report = importCoordinator.lastReport {
                    ImportReportBanner(report: report)
                }
                ReadiumSpikeView()
            }
            .navigationTitle("SimpleScribe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Import Files…") { pickerMode = .files }
                        Button("Import Folder (mp3s)…") { pickerMode = .folder }
                    } label: {
                        if importCoordinator.isImporting {
                            ProgressView()
                        } else {
                            Label("Import", systemImage: "square.and.arrow.down")
                        }
                    }
                    .disabled(importCoordinator.isImporting)
                }
            }
            .fileImporter(
                isPresented: Binding(
                    get: { pickerMode != nil },
                    set: { if !$0 { pickerMode = nil } }
                ),
                allowedContentTypes: pickerMode == .folder ? [.folder] : Self.importableContentTypes,
                allowsMultipleSelection: pickerMode != .folder
            ) { result in
                handlePickerResult(result)
            }
        }
    }

    private func handlePickerResult(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        Task { await importCoordinator.importFiles(urls) }
    }
}

/// Minimal, temporary surfacing of the last import's outcome -- imported count plus every
/// per-file failure reason (never swallowed, matching the importer's own discipline).
/// Phase 3 replaces this with real library UI.
private struct ImportReportBanner: View {
    let report: ImportReport

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Imported \(report.imported.count) book\(report.imported.count == 1 ? "" : "s")")
                .font(.subheadline.bold())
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

#Preview {
    RootView()
        .environment(ImportCoordinator(modelContainer: try! LibrarySchema.makeInMemoryContainer()))
}

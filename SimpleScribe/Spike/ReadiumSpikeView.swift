import SwiftUI
import os
import ReadiumShared
import ReadiumStreamer
import ReadiumNavigator

/// THROWAWAY Phase 1 de-risk spike. Opens a bundled sample EPUB through the Readium v3
/// pipeline (`AssetRetriever` -> `PublicationOpener` -> `EPUBNavigatorViewController`) and
/// renders it. Its only purpose is to retire the "does Readium resolve via SPM and render
/// an EPUB?" risk before Phases 2-4 depend on it. Delete once Phase 4 ships the real reader.
///
/// On success it emits `READIUM_SPIKE_OK ...` to the unified log and stdout so the build can
/// verify DW-1.5 from launch logs in addition to an on-screen screenshot.
struct ReadiumSpikeView: View {
    private static let log = Logger(subsystem: "com.simplescribe.app", category: "readium-spike")

    enum LoadState {
        case loading
        case ready(Publication)
        case failed(String)
    }

    @State private var state: LoadState = .loading

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView("Opening sample EPUB…")
            case .failed(let message):
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                    Text("Readium spike failed")
                        .font(.headline)
                    Text(message)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                }
            case .ready(let publication):
                EPUBNavigatorRepresentable(publication: publication)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .task { await openSample() }
    }

    private func openSample() async {
        guard
            let bundleURL = Bundle.main.url(forResource: "sample", withExtension: "epub"),
            let fileURL = FileURL(url: bundleURL)
        else {
            fail("sample.epub is missing from the app bundle")
            return
        }

        let httpClient = DefaultHTTPClient()
        let assetRetriever = AssetRetriever(httpClient: httpClient)
        let opener = PublicationOpener(
            parser: DefaultPublicationParser(
                httpClient: httpClient,
                assetRetriever: assetRetriever,
                pdfFactory: PDFKitPDFDocumentFactory()
            )
        )

        switch await assetRetriever.retrieve(url: fileURL) {
        case .failure(let error):
            fail("asset retrieve failed: \(error)")
        case .success(let asset):
            switch await opener.open(asset: asset, allowUserInteraction: false) {
            case .failure(let error):
                fail("publication open failed: \(error)")
            case .success(let publication):
                let title = publication.metadata.title ?? "(untitled)"
                let items = publication.readingOrder.count
                Self.log.notice("READIUM_SPIKE_OK title=\(title, privacy: .public) items=\(items, privacy: .public)")
                print("READIUM_SPIKE_OK title=\(title) items=\(items)")
                state = .ready(publication)
            }
        }
    }

    private func fail(_ message: String) {
        Self.log.error("READIUM_SPIKE_FAIL \(message, privacy: .public)")
        print("READIUM_SPIKE_FAIL \(message)")
        state = .failed(message)
    }
}

/// Bridges Readium's UIKit `EPUBNavigatorViewController` into SwiftUI for the spike.
private struct EPUBNavigatorRepresentable: UIViewControllerRepresentable {
    let publication: Publication

    func makeUIViewController(context: Context) -> UIViewController {
        do {
            return try EPUBNavigatorViewController(
                publication: publication,
                initialLocation: nil
            )
        } catch {
            let host = UIViewController()
            let label = UILabel()
            label.text = "Navigator init failed: \(error)"
            label.numberOfLines = 0
            label.textAlignment = .center
            label.translatesAutoresizingMaskIntoConstraints = false
            host.view.addSubview(label)
            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: host.view.centerXAnchor),
                label.centerYAnchor.constraint(equalTo: host.view.centerYAnchor),
                label.widthAnchor.constraint(lessThanOrEqualTo: host.view.widthAnchor, multiplier: 0.9)
            ])
            return host
        }
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

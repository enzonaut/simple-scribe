import SwiftUI

/// Placeholder root for Phase 1. The real adaptive library surface lands in Phase 3.
///
/// For this phase it hosts the throwaway Readium de-risk spike so the EPUB-rendering risk
/// can be verified in the simulator (DW-1.5). The spike screen is disposable and will be
/// removed once Phase 4 builds the real reader.
struct RootView: View {
    var body: some View {
        NavigationStack {
            ReadiumSpikeView()
                .navigationTitle("SimpleScribe")
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}

#Preview {
    RootView()
}

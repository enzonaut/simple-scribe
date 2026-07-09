import XCTest

/// DW-1.4: the domain core must never import a rendering engine, and the app target must
/// carry no networking code (on-device constraint).
///
/// The core package already enforces the first rule at compile time (it does not link
/// PDFKit/Readium/AVFoundation, so importing one is a build error). This test is the
/// belt-and-suspenders source scan the plan calls for, and it also covers the app target,
/// which the compiler cannot. It runs on the host under `swift test`, where `#filePath`
/// resolves to the real repo tree.
final class DependencyRuleScanTests: XCTestCase {

    private func repoRoot() -> URL {
        // .../SimpleScribeCore/Tests/SimpleScribeCoreTests/DependencyRuleScanTests.swift
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url
    }

    private func swiftFiles(under dir: URL) -> [URL] {
        guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) else { return [] }
        return e.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    private func grep(_ patterns: [String], in files: [URL]) -> [String] {
        var hits: [String] = []
        for file in files {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            for (idx, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue } // ignore comments
                for pattern in patterns where line.contains(pattern) {
                    hits.append("\(file.lastPathComponent):\(idx + 1): \(trimmed)")
                }
            }
        }
        return hits
    }

    func test_DW_1_4_core_has_no_forbidden_engine_imports() throws {
        let coreSources = repoRoot()
            .appendingPathComponent("SimpleScribeCore/Sources", isDirectory: true)
        var isDir: ObjCBool = false
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: coreSources.path, isDirectory: &isDir) && isDir.boolValue,
            "core sources not found at \(coreSources.path)"
        )

        let forbidden = [
            "import PDFKit",
            "import Readium",
            "import AVFoundation",
            "import AVKit"
        ]
        let hits = grep(forbidden, in: swiftFiles(under: coreSources))
        XCTAssertTrue(hits.isEmpty, "domain core imports a rendering engine:\n\(hits.joined(separator: "\n"))")
    }

    func test_DW_1_4_app_target_has_no_networking() throws {
        let appSources = repoRoot().appendingPathComponent("SimpleScribe", isDirectory: true)
        guard FileManager.default.fileExists(atPath: appSources.path) else {
            return XCTFail("app sources not found at \(appSources.path)")
        }

        // App-authored networking is disallowed (fully on-device). Readium's own HTTP client
        // (used only to serve local EPUB resources to the in-app webview over localhost) is a
        // dependency type, not one of these app-authored symbols, so it is not matched.
        let forbidden = [
            "import Network",
            "URLSession",
            "URLRequest",
            "NWConnection",
            "URLDataTask"
        ]
        let hits = grep(forbidden, in: swiftFiles(under: appSources))
        XCTAssertTrue(hits.isEmpty, "app target contains networking code:\n\(hits.joined(separator: "\n"))")
    }
}

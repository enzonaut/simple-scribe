// swift-tools-version:5.10
import PackageDescription

// SimpleScribeCore is the domain core (entities + library use cases).
// Dependency rule: it links ONLY Foundation + SwiftData. It must never depend on
// PDFKit, Readium, or AVFoundation — those are rendering-engine infrastructure that
// lives in the app target. Attempting to import them here is a compile error, which
// is the strongest possible enforcement of DW-1.4.
let package = Package(
    name: "SimpleScribeCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14) // enables fast host-side `swift test` for SwiftData logic
    ],
    products: [
        .library(name: "SimpleScribeCore", targets: ["SimpleScribeCore"])
    ],
    targets: [
        .target(name: "SimpleScribeCore"),
        .testTarget(
            name: "SimpleScribeCoreTests",
            dependencies: ["SimpleScribeCore"]
        )
    ]
)

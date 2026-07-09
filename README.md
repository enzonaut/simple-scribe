# simple-scribe

A lightweight, local-first ereader for PDFs, EPUBs, and audiobooks on iPhone and iPad.

## Requirements

- Xcode 26+ (iOS 17 deployment target).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) — the Xcode
  project is generated from `project.yml`, which is the source of truth. The generated
  `SimpleScribe.xcodeproj` is git-ignored.

## Getting started

```sh
xcodegen generate          # regenerate SimpleScribe.xcodeproj from project.yml
open SimpleScribe.xcodeproj
```

## Layout

| Path | Role |
|------|------|
| `SimpleScribeCore/` | Domain core as a local Swift package: SwiftData models (`Book`, `BookCollection`, `PositionState`) and the `LibraryStore` use cases. Links only Foundation + SwiftData. **Never** imports a rendering engine (PDFKit/Readium/AVFoundation) — enforced at compile time by being a separate package. |
| `SimpleScribe/App/` | SwiftUI app entry + placeholder root. |
| `SimpleScribe/Spike/` | Throwaway Phase 1 Readium de-risk spike (removed in Phase 4). |
| `SimpleScribe/Resources/` | Bundled assets (spike sample EPUB + its generator script). |

The dependency rule (Clean Architecture): rendering engines live only in the app target,
behind seams; the domain core stays free of them.

## Tests

```sh
# Fast domain-logic + persistence tests, run on the host:
cd SimpleScribeCore && swift test

# App build/launch + Readium render, on a simulator:
xcodebuild build -project SimpleScribe.xcodeproj -scheme SimpleScribe \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
```

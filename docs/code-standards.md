<!-- base-commit: f1088d25786c6039eeff03314da9037267f2c2b3 -->
<!-- generated: 2026-07-03 -->

# Code Standards

## Forbidden Patterns

**Never import a rendering engine (PDFKit/Readium/AVFoundation) from `SimpleScribeCore`.**
The domain-core SPM package links only `Foundation` + `SwiftData`, so this is a compile
error in the package itself, but it's also enforced by a source scan
(`SimpleScribeCore/Tests/SimpleScribeCoreTests/DependencyRuleScanTests.swift`) so the same
rule holds even for files the compiler can't check (the app target):
```swift
// From DependencyRuleScanTests.swift -- belt-and-suspenders scan, not just a compiler check
let forbidden = ["import PDFKit", "import Readium", "import AVFoundation", "import AVKit"]
let hits = grep(forbidden, in: swiftFiles(under: coreSources))
XCTAssertTrue(hits.isEmpty, "domain core imports a rendering engine:\n\(hits.joined(separator: "\n"))")
```
Engine types live only in `SimpleScribe/Import/Extractors/` and `SimpleScribe/Features/{Reader,Player}/`.

**Never write app-authored networking code.** The same scan file forbids
`URLSession`/`URLRequest`/`NWConnection` anywhere under `SimpleScribe/` -- this is a fully
on-device app. Readium's internal `DefaultHTTPClient` is exempt (it only serves local EPUB
resources to the in-app WKWebView over localhost); it is a dependency type, not an
app-authored symbol the scan matches.

**Never let an engine's raw error reach the UI.** `ImportError`'s `reason:` associated
values hold Readium/PDFKit/AVFoundation diagnostics for *logging only*; `description` is a
fixed, plain-language sentence per case and must never interpolate `reason` (Nielsen #9 -- see `SimpleScribe/Import/ImportError.swift`):
```swift
// BAD -- leaks "PublicationOpenError.reading(ReadError.access(...))" into the failure banner
case .corruptFile(let reason): return "This file couldn't be read (\(reason))."

// GOOD -- plain language; the detailed reason is logged separately in BookImporter
case .corruptFile: return "This file couldn't be read. It may be corrupted."
```

**Never derive UI state from `String.hashValue` / `Int.hashValue`.** They're seeded
randomly per process, so anything built on them (a stable placeholder color, a stable sort
key) silently changes every launch. Use an explicit deterministic hash instead
(`BookCoverView.stableHash`, FNV-1a over `unicodeScalars`) -- see
`SimpleScribe/Features/Library/BookCoverView.swift`.

## Code Examples

### View models: `@MainActor @Observable`, explicit `refresh()`, no live SwiftData observation
```swift
// From SimpleScribe/Features/Library/LibraryViewModel.swift
@MainActor
@Observable
final class LibraryViewModel {
    let store: LibraryStore
    private(set) var allBooks: [Book] = []
    private(set) var filteredBooks: [Book] = []

    var filterState = LibraryFilterState() {
        didSet { recomputeFilteredBooks() }
    }

    // Every mutating action calls refresh() explicitly afterward instead of relying on a
    // live @Query -- at personal-library scale a full re-fetch is negligible, and every
    // state transition stays easy to reason about (no implicit observation to trace).
    func createCollection(name: String) {
        do {
            try store.createCollection(name: name)
            refresh()
        } catch {
            errorMessage = Self.message(for: error)
        }
    }
}
```
Same shape in `ImportCoordinator` and `PlaybackService` -- one `@MainActor @Observable`
class per screen-level concern, constructed once in `SimpleScribeApp.init()` and threaded
down by parameter, never re-created per view.

### Deep-module helpers: one verb, hides its engine, orchestrator stays thin
```swift
// DO -- from SimpleScribe/Features/Library/BookDeleter.swift
// Combines the SwiftData half (LibraryStore, Core) and the on-disk half (ContainerFileStore,
// app-only) behind one call. Order is deliberate: delete the record first (safe failure if
// it throws), then best-effort remove the file -- a failed removal only orphans bytes, never
// leaves a Book pointing at a missing file.
enum BookDeleter {
    @MainActor
    static func delete(_ book: Book, from store: LibraryStore) throws {
        let relativePath = book.relativePath
        try store.deleteBook(book)
        ContainerFileStore.removeCopy(relativePath: relativePath)
    }
}

// DON'T -- inlining both steps at the call site (LibraryViewModel.deleteBook) would leak
// ContainerFileStore's "Books/<hash>/..." convention into the view model and make the
// delete-order invariant untestable in isolation.
```

## Error Handling

Typed, `Equatable` error enums per subsystem -- never a bare `Error`/`NSError` crossing a
module boundary. Each carries exactly what its callers need to react, nothing engine-specific:
```swift
// SimpleScribe/Import/ImportError.swift -- the import barricade's error type
enum ImportError: Error, Equatable, CustomStringConvertible {
    case unsupportedType, emptyFile, drmProtected, folderHasNoSupportedAudio
    case corruptFile(reason: String)   // reason: for logs only, see Forbidden Patterns
    case ioFailure(reason: String)
    var description: String { /* fixed plain-language sentence per case */ }
}
```
Siblings: `LibraryError` (`SimpleScribeCore/Sources/SimpleScribeCore/Library/LibraryError.swift`,
`.duplicateCollectionName`/`.emptyCollectionName`), `ReaderLoadError`
(`SimpleScribe/Features/Reader/ReaderLoadError.swift`, `.fileMissing`/`.unrenderable`).

**Barricade discipline in `Import/`:** every extractor (`PDFMetadataExtractor`,
`EPUBMetadataExtractor`, `AudioMetadataExtractor`) throws only `ImportError` -- never lets a
`PDFKit`/`Readium`/`AVFoundation` error type escape -- so everything downstream of a `Book`
that `BookImporter` returns can assume it's valid. One file's failure never aborts a batch:
```swift
// SimpleScribe/Import/BookImporter.swift
for url in urls {
    do {
        imported.append(try await importOne(url))
    } catch let error as ImportError {
        failures.append((url, error))   // this file failed; the loop continues
    } catch {
        failures.append((url, .ioFailure(reason: error.localizedDescription)))
    }
}
```
View-model layer: mutating `LibraryStore`/`BookDeleter` calls are wrapped in `do/catch` and
turned into `viewModel.errorMessage` (never swallowed, shown as an alert) -- see
`LibraryViewModel.createCollection`/`deleteBook`.

## Testing Patterns

Two suites: `swift test --package-path SimpleScribeCore` (pure domain logic, no
UIKit/SwiftData-engine dependency) and the `SimpleScribeTests` Xcode target (everything
that touches SwiftUI, PDFKit, Readium, AVFoundation, or the app's own types), run via
`xcodebuild test -scheme SimpleScribe`.

Naming: `test_DW_<phase>_<item>_<behavior>` when the test proves a specific "done-when"
plan requirement (grep `test_DW_` -- 24+ files use it), plain `test_<behavior>` for
supporting/regression cases. Both styles read as a sentence, not `testFoo1`:
```swift
// SimpleScribeTests/BookDeleterTests.swift
func test_DW_3_6_delete_removes_book_record_and_container_file() async throws { ... }
func test_DW_3_6_delete_is_idempotent_about_already_missing_files() async throws { ... }
```

In-memory SwiftData container is the standard fixture, from the single schema source of
truth -- never a hand-rolled `Schema`:
```swift
// Every ...Tests.swift that touches persistence does this in setUpWithError()
container = try LibrarySchema.makeInMemoryContainer()
store = LibraryStore(container: container)   // or ModelContext(container) directly
```
When a test needs a `Book` bound to a *different* context than the one under test (e.g. a
book fresh out of an `ImportReport`), re-fetch it through the store first -- mirrors how
production code (`LibraryViewModel`) always hands helpers a book it already fetched through
`store`, never a book from a foreign context (see `BookDeleterTests.storeBook(withTitle:)`).

Real fixture files over mocks: `SimpleScribeTests/Fixtures.swift` resolves bundled
`.pdf`/`.epub`/`.m4b`/mp3-folder fixtures by name; `BookImporter`/`PDFDocument`/Readium run
for real against them -- no PDFKit/Readium/AVFoundation mocking layer exists in this codebase.

Concurrency/timing tests poll or sleep with generous margins rather than asserting on exact
timing (`SimpleScribeTests/PositionAutosaverTests.swift` uses 2-3x margins on debounce
windows; `SimpleScribeTests/ImportCoordinatorTests.swift` polls `isImporting` up to a
ceiling instead of one fixed sleep).

## Naming

Files match their single primary type 1:1 (`BookDeleter.swift` → `enum BookDeleter`,
`LibraryViewModel.swift` → `final class LibraryViewModel`) -- never multiple unrelated types
per file, never a type split across files.

Domain terms -- use these, not generic synonyms:
- "book" (`Book`) never "item"/"document" -- covers PDF, EPUB, *and* audiobook uniformly.
- "collection" (`BookCollection`) never "tag"/"folder", even though the UI behavior is
  tag-like (a book can be in several at once, DW-3.2).
- "container" for the app's on-disk sandbox root (`ContainerFileStore`, `relativePath`
  relative to it) -- never "documents dir" in code/comments once past the one place that
  resolves it.
- "reason" as the parameter name for a human-diagnostic string carried by an error case
  (`corruptFile(reason:)`, `ioFailure(reason:)`, `unrenderable(reason:)`) -- consistent
  across all three error enums.

Booleans: `is`/`has` prefix, framed as a question (`isImporting`, `isLibraryEmpty`,
`isZeroMatch`, `hasProtectedContent`) -- never bare adjectives.

Test helper naming: a private factory named `make<Type>` or `insert<Type>` per test file,
never inline `Book(...)` literals repeated across test methods -- see `insertBook(_:in:)` in
`LibraryViewModelTests.swift`, `makeBook(_:in:)` in `LibraryStoreFilterTests.swift`.

## File Organization

```
SimpleScribeCore/Sources/SimpleScribeCore/
├── Models/          # @Model classes + LibrarySchema (the one place a ModelContainer is built)
└── Library/         # LibraryStore (query/CRUD), LibraryError, LibraryFilter -- engine-free

SimpleScribe/
├── App/             # SimpleScribeApp (composition root), RootView
├── Import/          # BookImporter, ImportCoordinator, ImportError, ContainerFileStore
│   └── Extractors/  # One extractor per format: PDF/EPUB/Audio*Extractor
└── Features/
    ├── Library/     # LibraryViewModel + every Library screen/view
    ├── Reader/       # PDF/EPUB loaders, views, ReaderLoadError
    └── Player/       # PlaybackService + its single-purpose helpers (PartListBuilder, etc.)
```
Rule: a "Feature" gets its own directory under `Features/` with its view model (if any) and
every view co-located -- not split by "views/" vs "viewmodels/" top-level directories. Tests
live in one flat `SimpleScribeTests/` (app target) or
`SimpleScribeCore/Tests/SimpleScribeCoreTests/` (package), named after the type they cover,
not mirrored into subdirectories.

`project.yml` (xcodegen) is the single source of truth for the Xcode project -- the `.xcodeproj`
is generated, never hand-edited. Adding a file under `SimpleScribe/` or `SimpleScribeTests/`
requires `xcodegen generate` before it's visible to `xcodebuild`.

## Technology Decisions

- **SwiftData, one schema, one call site.** `LibrarySchema` (`SimpleScribeCore/Sources/.../Models/LibrarySchema.swift`)
  is the *only* place a `Schema`/`ModelContainer` is constructed, for both the app
  (`makeContainer()`) and every test (`makeInMemoryContainer()`) -- never a second ad hoc
  schema definition anywhere else.
- **Readium 3.10.0 pinned exact version** (`project.yml`, `exactVersion: "3.10.0"`), app
  target only -- the domain core physically cannot depend on it (see Forbidden Patterns).
- **PDFKit/AVFoundation are first-party and dependency-free**, deliberately chosen over any
  third-party PDF/audio library -- see the plan's technology-decision notes referenced in
  `PDFMetadataExtractor.swift`/`AudioMetadataExtractor.swift` doc comments.
- **In-memory filtering, not compound `@Query` predicates.** `LibraryStore.books(filter:)`
  fetches everything and filters/searches in Swift (union-include, exclusion-wins,
  diacritic-insensitive search) because SwiftData predicates express that poorly; this is
  a deliberate tradeoff that's fine at personal-library scale -- don't "fix" it into a
  predicate without re-checking that scale assumption.
- **Content-hash addressed storage.** Every imported file is copied to
  `Books/<sha256-hex>/...` (`ContainerFileStore`) so duplicate detection is a prefix check,
  not a schema column -- never add a separate "is duplicate" flag or hash column to `Book`.

## Exemplar Files

**`SimpleScribe/Import/BookImporter.swift`** -- demonstrates: barricade error handling
(engine errors never escape), per-file batch resilience, rollback-on-failure via explicit
`catch` + `ContainerFileStore.removeCopy`, and the plain-diagnostic-vs-user-message split
(`ImportError.description` vs the `logDetailedReason` logging helper).

**`SimpleScribe/Features/Library/LibraryViewModel.swift`** -- demonstrates: `@MainActor
@Observable` view-model shape, explicit `refresh()` over live observation, typed-error-to-
`errorMessage` translation, and delegating irreversible operations (`deleteBook`) to a
dedicated deep module (`BookDeleter`) instead of inlining them.

**`SimpleScribeCore/Sources/SimpleScribeCore/Library/LibraryStore.swift`** -- demonstrates: a
deep module over SwiftData (`@MainActor final class` wrapping one `ModelContext`), pure
value-type query input (`LibraryFilter`) versus persisted model output, and keeping
engine/container conventions (file paths) entirely out of the Core package.

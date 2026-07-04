# Plan: Lightweight ereader app (simple-scribe)
**Created:** 2026-07-03
**Status:** complete
**Started:** 2026-07-03 09:05
**Completed:** 2026-07-03 15:32
**Duration:** 2026-07-03 09:05 -> 15:32 (~6.5h)
**Workspace:** branch: feature/lightweight-ereader
**Complexity:** medium
---
## Context
The user's PDFs, EPUBs, and audiobooks live in bloated apps with weak organization.
Build one lightweight, local-first app for iPhone and iPad: import via Files/share sheet, organize with tag-style collections (a book can be in many), filter by collections including exclusion, search by title/author, and read/listen with the essentials (position memory, font size, playback speed).
Research doc: `.code-foundations/research/2026-07-03-lightweight-ereader-iphone.md`.

## Constraints
- Native Swift/SwiftUI, universal iPhone + iPad with adaptive layouts (not scaled-up iPhone UI).
- Fully on-device: no sync, no accounts, no store, no network features.
- Essentials-only reading: remember position, font size (text), playback speed (audio). No highlights/notes/themes in v1.
- Import via Files app / share sheet only.
- Built for the user first, but avoid decisions that block a future App Store release.
- iOS 17+ (SwiftData).

## Chosen Approach
**SwiftData as library source of truth** -- imported files are copied into the app container; a SwiftData store holds Book/Collection models, positions, and metadata.
First-party, zero added persistence dependencies, natural many-to-many for tags, and personal-scale search is trivial in memory.
Reader engines (PDFKit, Readium, AVFoundation) stay behind protocol seams so the library core never imports them.
**Fallback:** GRDB (SQLite) if SwiftData hits a correctness or performance wall.

## Rejected Approaches
- **GRDB (SQLite):** FTS5 and raw SQL power are overkill for title/author search at personal-library scale; adds a dependency.
- **Filesystem as truth + JSON sidecars:** many-to-many tags and positions in JSON are fragile; hand-rolls atomicity a database gives free.

---
## Implementation Phases

### Phase 1: Foundation
**Model:** opus
**Skills:** aposd-designing-deep-modules, ca-architecture-boundaries
**Gate:** Full

**Goal:** Create the app project and domain core: SwiftData persistence with Book/Collection models and a `LibraryStore` that answers filtered, searched library queries.

**Scope:**
- IN: Xcode project (universal iPhone+iPad, iOS 17+, builds and launches in simulator); SwiftData models -- `Book` (title, author, format, relative file path, cover data, addedAt, per-format position state), `Collection` (unique name), many-to-many; `LibraryStore` query + collection CRUD + tag/untag; unit tests for filter/search semantics; Readium de-risk spike -- SPM dependency resolves and a sample EPUB renders in a throwaway debug screen (proves the plan's main technical risk before Phases 2-3 are sunk).
- OUT: all real UI (placeholder root only), import, rendering engines in the domain core.

**Constraints:** Domain core must not import PDFKit/Readium/AVFoundation (dependency rule).
Store file paths relative to the app container (absolute container paths change across reinstalls).
Position state is engine-opaque: locator string + progress fraction per book.

**Edge cases:** empty include set means all books; a book both included and excluded -> exclusion wins; search is case/diacritic-insensitive; deleting a collection never deletes its books.

**Approach notes:** SwiftData over GRDB -- user decision. Collections are tags, not folders -- user decision.
**File hints:** greenfield -- establish layout (`App/`, `Models/`, `Library/`).
**Depends on:** nothing | **Unlocks:** Phases 2, 3
**Produces:** SwiftData schema + `LibraryStore.books(filter: LibraryFilter) -> [Book]` where `LibraryFilter { include: Set<Collection.ID>, exclude: Set<Collection.ID>, search: String? }`

**Done when:**
- [ ] DW-1.1: App builds and launches in iPhone and iPad simulators.
- [ ] DW-1.2: Unit tests pass for include/exclude/search semantics, including exclusion-wins and empty-include cases.
- [ ] DW-1.3: Book/Collection many-to-many round-trips through SwiftData; deleting a collection keeps its books.
- [ ] DW-1.4: Domain core has zero imports of PDFKit/Readium/AVFoundation.
- [ ] DW-1.5: Readium spike renders a sample EPUB in the simulator (dependency risk retired).

**Difficulty:** MEDIUM
**Uncertainty:** SwiftData many-to-many + predicate quirks; fallback is in-memory filtering over fetched books.

### Phase 2: Import pipeline
**Model:** sonnet
**Skills:** cc-defensive-programming
**Gate:** Full

**Goal:** Import PDF/EPUB/audio files from the Files picker and share sheet: validate, copy into the app container, extract metadata + cover, create Book records.

**Scope:**
- IN: in-app file picker + document-type registration ("Copy to" share sheet -> `onOpenURL`); barricade validation (type sniffed, unreadable files rejected); metadata/cover extraction -- EPUB via Readium parser, PDF via PDFKit, audio via AVAsset; folder-of-mp3s grouped into one Book with ordered parts; duplicate detection.
- OUT: library browsing UI (a plain import button suffices until Phase 3), network/OPDS import.

**Constraints:** The importer is the barricade -- all file validation lives here; downstream assumes valid Books.
Per-file failures are surfaced, never swallowed.
A failed file leaves no partial state (no orphan copies, no half-created Books).
Import runs async off the main actor; handle security-scoped resource access for picker URLs.

**Edge cases:** corrupt or DRM-encrypted file -> rejected with reason; zero-byte file; re-import of identical file -> no duplicate Book; missing metadata -> filename as title; mp3 part ordering by track number, then filename.

**Approach notes:** Support both single-file (m4b/m4a) and folder-of-mp3s audiobooks -- user unsure of his files' shape.
**File hints:** `Import/` module; Info.plist document types.
**Depends on:** Phase 1 | **Unlocks:** Phase 3
**Produces:** `BookImporter.importFiles(_ urls: [URL]) async -> ImportReport` where `ImportReport { imported: [Book], failures: [(URL, ImportError)] }`
**Security-sensitive:** yes -- parses untrusted files (EPUB/PDF/audio from anywhere)
**Rollback:** on any per-file validation/copy/insert failure, delete that file's partial container copy and any created Book/relationships before the report returns; other files in the batch proceed.

**Done when:**
- [ ] DW-2.1: Importing a sample PDF, EPUB, m4b, and mp3 folder each produces a Book with title/author/cover where present.
- [ ] DW-2.2: A corrupt/unsupported file is rejected with a reason; no partial Book or orphan file remains.
- [ ] DW-2.3: Re-importing the same file creates no duplicate Book.
- [ ] DW-2.4: Both the file picker and "Copy to" share-sheet path reach the importer in the simulator.
- [ ] DW-2.5: Missing metadata falls back to filename-as-title.

**Difficulty:** MEDIUM
**Uncertainty:** Readium parser API surface for metadata-only use; fallback is minimal own EPUB OPF parse for title/author/cover.

### Phase 3: Library UI
**Model:** sonnet
**Skills:** design-for-ai:usability
**Gate:** Full

**Goal:** The adaptive library surface -- browse books with covers, manage collections, filter with include/exclude, search, import.
This is the app's differentiator.

**Scope:**
- IN: library grid with covers + reading progress; `NavigationSplitView` (iPad sidebar for collections, compact equivalent on iPhone); collection CRUD + assigning books to multiple collections; book deletion (context menu/swipe) removing the Book record and its container files; filter UI with simultaneous include and exclude; `.searchable` title/author search composing with filters; import button wired to `BookImporter` with progress and per-file failure display; empty states (first run, zero matches).
- OUT: reader/player screens (placeholder destinations until Phases 4-5), settings, theming.

**Constraints:** Active filters stay visible while browsing (recognition over recall, Nielsen #6); exclusion is visually distinct from inclusion.
Import failures shown with reasons (Nielsen #9).
iPad exploits the canvas (sidebar + wider grid), not scaled-up iPhone UI -- user constraint.

**Edge cases:** empty library -> import call-to-action; zero-match filter combo -> "no matches" with one-tap clear; long titles truncate gracefully; missing cover -> generated placeholder; collection deletion is confirmed first (irreversible -- the tag and its assignments are gone).

**Approach notes:** none -- UI patterns are the build agent's latitude within the constraints above.
**File hints:** `Features/Library/`.
**Depends on:** Phases 1, 2 | **Unlocks:** Phases 4, 5
**Produces:** Navigation seam -- `BookDestination.view(for: Book) -> some View` routing on `book.format`; Phases 4-5 replace its placeholders.
**Rollback:** book and collection deletion are irreversible (files/tags gone) -- point of no return; mitigation is an explicit confirmation dialog on both.

**Done when:**
- [ ] DW-3.1: Library shows imported books; iPhone and iPad layouts differ appropriately (iPad sidebar).
- [ ] DW-3.2: Collections can be created/renamed/deleted; a book can belong to several at once.
- [ ] DW-3.3: Include + exclude filters compose; exclusion wins; active filters visible with one-tap clear.
- [ ] DW-3.4: Search narrows by title/author and composes with active filters.
- [ ] DW-3.5: Import from the UI shows progress and surfaces per-file failures; both empty states render.
- [ ] DW-3.6: Deleting a book (after confirmation) removes it from the library and its files from the container.

**Difficulty:** MEDIUM
**Uncertainty:** SwiftData `@Query` with dynamic compound predicates; fallback is view-model-level fetch + in-memory filter.

### Phase 4: Text readers (PDF + EPUB)
**Model:** sonnet
**Skills:** aposd-designing-deep-modules
**Gate:** Full

**Goal:** PDF (PDFKit) and EPUB (Readium) reading screens with position memory and adjustable EPUB font size.

**Scope:**
- IN: PDFKit `PDFView` wrapped for SwiftUI with page navigation; Readium SPM dependency + EPUB navigator wrapped for SwiftUI; position persisted to the Book (engine-opaque locator + progress fraction) on change, surviving app kill; EPUB font size control; both screens registered in `BookDestination`.
- OUT: highlights, notes, themes, in-book search, dictionary, brightness; audio (Phase 5).

**Constraints:** Engines stay behind the reader seam -- the library core keeps zero PDFKit/Readium imports (Phase 1 dependency rule).
Positions persist on change (debounced), not only on close -- a crash must not lose the session.

**Edge cases:** book file missing from disk -> error state, never a crash; file that passed import but fails to render -> error state; first open starts at the beginning; relaunch resumes exactly.

**Approach notes:** Readium for EPUB -- user decision. Font size is a global reader preference (essentials scope), not per-book.
**File hints:** `Features/Reader/`; Xcode project SPM manifest.
**Depends on:** Phase 3 | **Unlocks:** done
**Produces:** PDF + EPUB screens registered in `BookDestination`; `ReaderPreferences.epubFontSize: Double` (UserDefaults-backed); positions persist via `Book.positionState` (opaque locator string + `progress: Double`).
**Security-sensitive:** yes -- renders untrusted EPUB/PDF content (PDFKit/Readium parse the full file)

**Done when:**
- [ ] DW-4.1: A PDF opens, pages navigate, and reopening after app relaunch resumes the last page.
- [ ] DW-4.2: An EPUB opens paginated via Readium and resumes its locator after relaunch.
- [ ] DW-4.3: EPUB font size adjusts live and persists.
- [ ] DW-4.4: Missing or unrenderable file shows an error state, never crashes.
- [ ] DW-4.5: Library progress reflects the reading session afterward.

**Difficulty:** HIGH
**Uncertainty:** Readium navigator embedding in SwiftUI (UIKit wrapping, version pinning); fallback is a pinned known-good Readium release and UIKit container view controller.

### Phase 5: Audio player
**Model:** sonnet
**Skills:** cc-routine-and-class-design
**Gate:** Full

**Goal:** Audiobook playback: play/pause, seek, speed, chapters/parts, position memory, background audio with lock screen controls.

**Scope:**
- IN: a `PlaybackService` hiding AVFoundation (single owner of the `AVAudioSession`; `AVQueuePlayer` for multi-part books); speed control; chapter list from m4b metadata, parts from mp3 grouping; position persisted on pause/interruption/periodic tick; background-audio capability + Now Playing info + remote commands (play/pause, skip +/-15s); player screen (cover, scrubber, chapter/part picker) behind `BookDestination`.
- OUT: sleep timer, mini-player, CarPlay, bookmarks -- deferred.

**Constraints:** AVFoundation stays inside `PlaybackService` (containment; library core clean).
Interruptions (calls, route changes) pause and preserve position; unplugging headphones pauses.
Position saving must survive relaunch and background termination.

**Edge cases:** part boundary auto-advances seamlessly; relaunch resumes book + part + offset; m4b without chapter metadata -> single-chapter fallback; simultaneous open of a second audiobook stops the first.

**Approach notes:** Playback speed persists per book (audiobook convention). Skip buttons are +/-15s.
**File hints:** `Features/Player/`; background-audio mode in target capabilities.
**Depends on:** Phase 3 | **Unlocks:** done
**Produces:** Player screen registered in `BookDestination` for audio books; `PlaybackService` contract: `load(Book)`, `play()`, `pause()`, `seek(to: TimeInterval)`, `skip(by: TimeInterval)`, `rate: Double`, `currentChapter/parts`, `position: BookPosition` (observable).
**Security-sensitive:** yes -- decodes untrusted audio files via AVFoundation

**Done when:**
- [ ] DW-5.1: An m4b plays with its chapter list; an mp3-folder book auto-advances across parts.
- [ ] DW-5.2: Speed adjusts live and persists per book across relaunch.
- [ ] DW-5.3: Relaunch resumes the right book, part, and offset.
- [ ] DW-5.4: Audio continues in background; lock screen shows metadata with working play/pause/skip.
- [ ] DW-5.5: Interruptions and route changes pause playback with position preserved.

**Difficulty:** MEDIUM
**Uncertainty:** chapter-metadata variance across m4b encoders; fallback is single-chapter playback.

---
## Test Coverage
**Level:** High on logic, pragmatic on UI (enzonaut's standing default, ~/APP-DEFAULTS.md).
Unit tests cover domain and import logic; UI flows are verified in the simulator against DW items.

## Test Plan
Unit (U), Integration (I), Simulator-verified (S). Dirty tests marked (D).

Phase 1 -- LibraryStore semantics:
- [ ] U: empty include set returns all books (boundary)
- [ ] U: single-collection include filters correctly
- [ ] U: include + exclude compose; book in both -> excluded (D)
- [ ] U: exclude-only filtering
- [ ] U: search is case- and diacritic-insensitive; matches author; composes with filters
- [ ] U: empty search string applies no search filter (boundary)
- [ ] I: Book/Collection many-to-many round-trip; deleting a collection keeps books (D)
- [ ] U: position state round-trips (locator + progress)
- [ ] S: app builds and launches on iPhone and iPad simulators (DW-1.1)
- [ ] U: import-scan gate -- domain core has zero PDFKit/Readium/AVFoundation imports; app target has no networking code (on-device constraint) (DW-1.4)
- [ ] S: Readium spike renders sample EPUB (DW-1.5)

Phase 2 -- importer barricade:
- [ ] I: valid PDF, EPUB, m4b, mp3-folder each import with metadata/cover (DW-2.1)
- [ ] U: corrupt file rejected; no partial Book or orphan file (D)
- [ ] U: zero-byte file rejected (D, boundary)
- [ ] U: unsupported type rejected with reason (D)
- [ ] U: duplicate import creates no duplicate Book (D)
- [ ] U: missing metadata -> filename-as-title (D)
- [ ] U: mp3 ordering by track number; missing track numbers -> filename order (D, boundary)
- [ ] I: one bad file in a batch does not abort the rest; failure appears in report (D)
- [ ] S: file picker and "Copy to" share-sheet path both reach the importer in the simulator (DW-2.4)

Phase 3 -- library UI (simulator):
- [ ] S: iPhone vs iPad layouts (iPad sidebar) (DW-3.1)
- [ ] S: collection CRUD + multi-assign (DW-3.2)
- [ ] S: include/exclude chips, exclusion wins, visible active filters, one-tap clear (DW-3.3)
- [ ] S: search narrows by title/author and composes with active filters (DW-3.4)
- [ ] S: zero-match state and first-run empty state (D)
- [ ] S: import progress + per-file failure surfaced (D, DW-3.5)
- [ ] S: long titles truncate gracefully; missing cover shows generated placeholder (D)
- [ ] S: collection deletion asks for confirmation (D)
- [ ] S: book deletion asks for confirmation; book gone from library and files gone from container (D, DW-3.6)

Phase 4 -- text readers:
- [ ] S: PDF resume after relaunch (DW-4.1); EPUB locator resume (DW-4.2); font size persists (DW-4.3)
- [ ] S: file deleted from container -> error state, no crash (D, DW-4.4)
- [ ] S: file that imports but fails to render -> error state, no crash (D, DW-4.4)
- [ ] S: first open starts at the beginning (boundary)
- [ ] S: library progress updates after session (DW-4.5)

Phase 5 -- audio:
- [ ] S: m4b chapters; mp3-folder auto-advance (DW-5.1)
- [ ] U: per-book speed persistence (DW-5.2); no-chapter m4b -> single-chapter fallback (D)
- [ ] S: relaunch resume of book/part/offset (DW-5.3)
- [ ] S: background audio + lock screen controls (DW-5.4)
- [ ] S: interruption/route change pauses and preserves position (D, DW-5.5)
- [ ] S: opening a second audiobook stops the first (D)

## Assumptions
| Assumption | Confidence | Verify Before Phase | Fallback If Wrong |
|---|---|---|---|
| Readium v3 integrates via SPM into an iOS 17 SwiftUI app | HIGH | 1 (spike) | Pin known-good release; UIKit container VC |
| SwiftData many-to-many + compound predicates are adequate | MEDIUM | 1 | In-memory filtering; GRDB if hard wall |
| Xcode + iOS simulators available on this machine | HIGH | 1 | Surface to user immediately |
| m4b chapter metadata readable via AVAsset | MEDIUM | 5 | Single-chapter playback |
| "Copy to" share-sheet flow testable in simulator via Files app | MEDIUM | 2 | Verify picker path in sim; device test deferred |

## Decision Log
| Decision | Alternatives Considered | Rationale | Phase |
|---|---|---|---|
| SwiftData as source of truth | GRDB, JSON sidecars | First-party, personal scale, user picked A | 1 |
| Readium for EPUB | Custom WKWebView reader | Robustness over dependency weight (user) | 4 |
| Collections are tags (many-to-many) | Folders, smart collections | User choice; enables include/exclude | 1 |
| Universal iPhone + iPad | iPhone-only | User request | 3 |
| Global EPUB font size | Per-book | Essentials simplicity | 4 |
| Per-book playback speed | Global | Audiobook convention | 5 |
| ImportReport with per-file failures | throws on first failure | No silent failure; batch survives bad file | 2 |

---
## Notes
- Gotchas: security-scoped URL access for picker files; store container-relative paths only; background-audio capability required; pin Readium version.
- Deferred features (revival trigger): themes/margins/line spacing (daily-use friction); sleep timer (falling asleep mid-listen); highlights/notes/in-book search (study use emerges); folder sync / Calibre transfer (library outgrows share-sheet import); mini-player + CarPlay (regular in-car listening); iCloud position sync (second device); onboarding/App Store polish (decision to publish).
- Book deletion was added to Phase 3 at plan confirmation (user opted in 2026-07-03): imported files need an exit path.
---
## Execution Log

### Phase 1: Foundation (Gate: Full)
- [x] BUILD: Discovery + design + implementation (stub -> implement -> validate) complete
- [x] REVIEW: Verification passed (32/32 tests; fresh build+launch verified on iPhone 17 Pro and iPad Pro 11")
- [x] Committed
Commit: d90d32f
Summary: Domain core lives in local SPM package SimpleScribeCore (models Book/BookCollection/PositionState, LibraryStore.books(filter:) with include/exclude/search); app target SimpleScribe generated via xcodegen project.yml; Readium 3.10.0 resolved via SPM and proven by a working EPUB spike screen; downstream phases import SimpleScribeCore and register real screens in place of RootView placeholders.
Follow-up noted by review (non-blocking): silent `try?` save failures in LibraryStore tag/untag paths -- fix when touching LibraryStore next.

### Phase 2: Import pipeline (Gate: Full)
- [x] BUILD: Discovery + design + implementation complete (one stall mid-verification, resumed successfully)
- [x] REVIEW: Verification passed, 3-sample majority (samples 1 and 3 PASS with independent 58/58 test runs; majority reached)
- [x] Committed
Commit: f165590
Summary: BookImporter.importFiles -> ImportReport is live behind a FileKindSniffer barricade (magic-byte sniffing, DRM/zero-byte/corrupt rejection with reasons); files land as SHA-256-keyed copies under Books/<hash>/ giving content-based dedupe; folder-of-mp3s becomes one Book with track-ordered parts; both the .fileImporter picker and "Copy to" share-sheet (onOpenURL) paths verified live in the simulator; per-file rollback proven by tests; LibraryStore save paths now throw (Phase 1 follow-up resolved). RootView has a temporary Import menu + failure banner for Phase 3 to replace. Gotcha for UI phases: SwiftUI silently drops a second .fileImporter on the same view chain -- keep it single and mode-driven.

### Phase 3: Library UI (Gate: Full)
- [x] BUILD: Discovery + design + implementation complete
- [x] REVIEW: Verification passed (core 35/35 + app 54/54 re-run; UI flows screenshot-verified on iPhone and iPad by the reviewer)
- [x] Committed
Commit: d6326ce
Summary: LibraryView (NavigationSplitView: iPad persistent sidebar + grid, iPhone grid-first) with tri-state collection filter chips (include=blue check, exclude=red nosign, exclusion wins), always-visible ActiveFiltersBar with one-tap clear, .searchable title/author search composing with filters, collection CRUD + multi-membership sheet, confirmed book/collection deletion (BookDeleter removes container files), import behind toolbar with per-file failure banner; navigation seam BookDestination.view(for:) routes on book.format with ReaderPlaceholderView placeholders for Phases 4-5 to replace. Size-class must be read at window level, not inside split-view columns.
Follow-ups noted by review (non-blocking, fix at VERIFY): BookCoverView placeholder color uses String.hashValue (unstable across launches); ImportStatusBanner leaks raw Readium error internals; LibraryViewModel lacks dedicated unit tests; ImportCoordinator.importFiles has no re-entrancy guard.

### Phase 4: Text readers (Gate: Full)
- [x] BUILD: Discovery + design + implementation complete
- [x] REVIEW: Verification passed, 3-sample unanimous (independent 106/106 test re-runs; unit-evidence tier for relaunch flows -- interactive automation unavailable in reviewer sandboxes)
- [x] Committed
Commit: 922e9af
Summary: PDFReaderView (PDFKit) and EPUBReaderView (Readium navigator) registered in BookDestination; loaders classify fileMissing vs unrenderable into ReaderErrorView (no crashes); PositionAutosaver debounces engine-opaque locator writes through LibraryStore.updatePosition(_:for:) and flushes on disappear/background; ReaderPreferences.epubFontSize is global, clamped, UserDefaults-backed, applied live; Readium spike deleted. Note for E2E verify: live relaunch-resume click-through still unproven interactively -- cover it in the final simulator pass.

### Phase 5: Audio player (Gate: Full)
- [x] BUILD: Discovery + design + implementation complete
- [x] REVIEW: Verification passed, 3-sample unanimous (independent 155/155 test re-runs)
- [x] Committed
Commit: f1088d2
Summary: PlaybackService (single AVFoundation owner: AVQueuePlayer multi-part, AVAudioSession, Now Playing, remote commands) + helpers (PartListBuilder, ChapterListLoader with single-chapter fallback, PlaybackLocatorCoding part|offset, PlaybackSpeedStore per-book, NowPlayingInfoBuilder); AudioPlayerView registered in BookDestination (seam now takes playback:); background-audio mode in project.yml; positions flush on pause/interruption/route change/tick; second book stops the first; last placeholder deleted -- all three formats route to real screens.

### VERIFY (full-suite verification)
- [x] All review follow-ups fixed: deterministic FNV-1a cover colors, plain-language import errors (engine diagnostics log-only), ImportCoordinator re-entrancy queue, LibraryViewModelTests (12 tests)
- [x] Compiler warnings fixed (deprecated seek(to:), @ObservationIgnored token array); LSSupportsOpeningDocumentsInPlace declared
- [x] docs/code-standards.md regenerated from the real codebase
- [x] Full suites green: SimpleScribeCore 40/40, app 137/137; clean build zero code warnings (iPhone + iPad destinations)
Commit: e28bdd0

### E2E verification + fixes (post-plan, user task)
- [x] All 8 user journeys driven live on iPhone 17 Pro simulator: first-run, 3-format import, collections + include/exclude (exclusion wins), search composition, PDF relaunch-resume (page 3 of 5 exact), EPUB font-size persistence, audio resume/per-book speed/background playback (19s scratch m4b played to completion while backgrounded), confirmed deletion. Evidence: build/e2e-shots/ (gitignored).
- [x] All actionable findings fixed and committed (a2232b8): PDF cover aspect bug (extractor now bakes 2:3 canvas), grid bottom content margins, auto-dismissing success banner, alert-based delete confirmations (popover-adapted confirmationDialog drops Cancel), end-of-track play-state reset, real AX identifiers, multipage.pdf + book-long.m4b fixtures with resume tests.
- Known residual (documented in BookCoverView.swift): occasional unclipped paint with 2+ real covers on screen, traced to a CATransformLayer warning; appears to be an iOS 26.5 SDK bug -- revisit on SDK update.
- Suites after fixes: SimpleScribeCore 40/40, app 150/150.

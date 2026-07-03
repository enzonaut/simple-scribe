# Lightweight ereader app for iPhone

A local-first iPhone app for reading PDFs and EPUBs and listening to audiobooks, with tag-based collections and title/author search.

- **Date:** 2026-07-03
- **Status:** confirmed
- **Open questions:** audiobook file shapes (single-file m4b vs folder-of-mp3s) - support common cases, user will adapt.
- **Decided in planning (2026-07-03):** EPUB rendering uses the Readium Swift toolkit (user-confirmed; robustness over dependency weight). Platform is universal iPhone + iPad with adaptive layouts.

## Why this exists

Existing apps (Apple Books, BookPlayer, etc.) fail the user in two ways: they are bloated with store tabs, upsells, and sync nags, and their library organization is too weak.
The user also wants this partly as a build-it-himself project - the journey matters.
The core promise: just my files, well organized, nothing else.

## Who it's for

Built for the user personally first (sideload/TestFlight), but keep an eventual App Store release in mind.
No onboarding or store-review polish needed for v1, but avoid decisions that would block a public release later.

## Requirements

### Must have (v1)

1. **Formats:** read PDFs, read EPUBs, play audiobook files.
2. **Import:** via Files app and share sheet (iCloud Drive, Downloads, AirDrop). Fully on-device.
3. **Collections as tags:** a book can belong to many collections.
4. **Library filtering:** filter by any combination of collections, and exclude by collections (e.g. show "sci-fi" but not "finished").
5. **Search:** by title and author.
6. **Reading essentials:** open a book, remember reading/listening position, adjust font size (text) and playback speed (audio).

### Explicitly out of scope (v1)

- Sync, accounts, backup beyond standard iCloud app backup. Fully ephemeral: if the phone dies, re-import.
- Comfort features: themes, margins, line spacing, sleep timer.
- Power features: highlights, bookmarks, notes, in-book search, chapter navigation.
- Store, discovery, or any content acquisition inside the app.
- Folder sync or computer-to-phone transfer (share sheet only for now).

### Priorities

Library organization (tags + filter/exclude + search) is the differentiator.
Reading experience should be competent but minimal.

## Constraints

- **Platform:** iPhone and iPad (universal), native Swift/SwiftUI.
  iPad should take advantage of the larger canvas (e.g. adaptive layouts), not just scale up the iPhone UI.
- **Philosophy:** lightweight - small footprint, fast, no clutter.

## Feasibility notes

- **PDF:** PDFKit is first-party and solid.
- **Audio:** AVFoundation handles playback, speed, and position.
  Audiobook wrinkle: single-file m4b (embedded chapters) is easy; folder-of-mp3s needs grouping multiple files into one book with ordering. User is unsure which shape his files are - support the common cases.
- **EPUB:** the main technical risk. iOS has no system EPUB renderer. Options: Readium Swift toolkit or a WKWebView-based reader. Decide during planning.
- **Metadata:** EPUB/PDF/audio files carry title, author, and cover art that can populate the library automatically.

## Next step

`/code-foundations:plan .code-foundations/research/2026-07-03-lightweight-ereader-iphone.md`

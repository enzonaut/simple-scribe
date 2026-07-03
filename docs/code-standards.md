<!-- base-commit: d4e08ddc7008ba69cccedf0742b4f928a025d9c3 -->
<!-- generated: 2026-07-03 -->

# Code Standards

Greenfield repository - no code exists yet.
Conventions below are seeded from confirmed project decisions; the first implementation phases establish the rest, and this file must be regenerated once real code lands.

## Technology Decisions

| Decision | Choice | Why |
|----------|--------|-----|
| UI | Swift + SwiftUI, universal iPhone + iPad | User decision (research doc); native feel, lightweight, adaptive layouts on iPad |
| PDF rendering | PDFKit | First-party, zero dependencies |
| Audio playback | AVFoundation | First-party; handles speed, chapters, position |
| EPUB rendering | To be decided in plan | No system renderer; Readium Swift vs WKWebView-based |
| Persistence | On-device only | v1 is fully ephemeral; no sync, no accounts |

## File Organization

To be established in the first build phase. Follow standard SwiftUI app layout (feature-grouped folders, one primary type per file).

## Exemplar Files

None yet - the first phase's output becomes the exemplar.

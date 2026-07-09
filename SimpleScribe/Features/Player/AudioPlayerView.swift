import SimpleScribeCore
import SwiftUI

/// Audiobook player screen (DW-5.1-5.4): cover, scrubber within the current part, transport
/// controls (play/pause, +/-15s skip), a speed menu, and a chapter/part picker. Deliberately
/// does **not** flush position or stop playback on disappear/backgrounding the way
/// `PDFReaderView`/`EPUBReaderView` do -- background continuation is the point (DW-5.4).
/// Position instead stays fresh via `PlaybackService`'s own periodic tick and explicit
/// flush on pause/interruption/route change (DW-5.5).
struct AudioPlayerView: View {
    let book: Book
    let playback: PlaybackService

    private static let speedOptions: [Double] = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    var body: some View {
        Group {
            if let error = playback.loadError, playback.loadedBook == nil {
                ReaderErrorView(title: book.title, error: error)
            } else if playback.loadedBook?.id != book.id {
                // Either this book hasn't been asked for yet, or another book is still
                // loaded (about to be torn down by `load(_:)` in `.task` below) -- show a
                // brief loading state rather than a flash of the previous book's data.
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                content
            }
        }
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        // PB-2: same principal-item "toolbar subtitle" pattern the PDF/EPUB readers use
        // (`ReaderProgressTitle`, `Features/Reader`) -- `playback.position` ticks forward
        // as the book plays (`PlaybackService.recomputePosition`), so this stays live once
        // loaded. Before `playback.loadedBook` catches up to `book` (or if it's still
        // showing a previous book while tearing down), fall back to the book's own
        // persisted position rather than another book's live one.
        .toolbar {
            ToolbarItem(placement: .principal) {
                ReaderProgressTitle(title: book.title, progress: displayedProgress)
            }
        }
        .task(id: book.id) {
            if playback.loadedBook?.id != book.id {
                playback.load(book)
            }
        }
    }

    private var content: some View {
        VStack(spacing: 20) {
            BookCoverView(book: book)
                .frame(maxWidth: 260)
                .padding(.top, 12)

            VStack(spacing: 4) {
                Text(playback.currentChapter?.title ?? partTitle)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                if let author = book.author {
                    Text(author)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            scrubber

            transportControls

            HStack {
                speedMenu
                Spacer()
                navigationMenu
            }
            .padding(.horizontal)

            Spacer()
        }
        .padding()
        // `.accessibilityElement(children: .contain)` is load bearing, not decorative:
        // without it, this container's own `.accessibilityIdentifier("AudioPlayerView")`
        // was found, live, to shadow every descendant button's own identifier --
        // `PlayPauseButton`/`SkipBackward15`/`SkipForward15` all reported back
        // "AudioPlayerView" to the accessibility tree instead of their own set
        // identifiers, making them unfindable by identifier for UI automation/VoiceOver
        // targeting. `.contain` tells UIKit's accessibility bridge this is a proper
        // container with its own identity boundary, so descendants keep theirs.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("AudioPlayerView")
    }

    private var displayedProgress: Double {
        playback.loadedBook?.id == book.id ? playback.position.progress : book.position.progress
    }

    private var partTitle: String {
        guard playback.parts.count > 1, playback.parts.indices.contains(playback.currentPartIndex) else {
            return book.title
        }
        return playback.parts[playback.currentPartIndex].title
    }

    private var scrubber: some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(
                    get: { playback.currentTime },
                    set: { playback.seek(to: $0) }
                ),
                in: 0...max(playback.currentPartDuration, 1)
            )
            HStack {
                Text(Self.format(playback.currentTime))
                Spacer()
                Text(Self.format(playback.currentPartDuration))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
    }

    private var transportControls: some View {
        HStack(spacing: 36) {
            Button {
                playback.skip(by: -15)
            } label: {
                Image(systemName: "gobackward.15")
                    .font(.title)
            }
            .accessibilityIdentifier("SkipBackward15")

            Button {
                playback.isPlaying ? playback.pause() : playback.play()
            } label: {
                Image(systemName: playback.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 56))
            }
            .accessibilityIdentifier("PlayPauseButton")

            Button {
                playback.skip(by: 15)
            } label: {
                Image(systemName: "goforward.15")
                    .font(.title)
            }
            .accessibilityIdentifier("SkipForward15")
        }
    }

    private var speedMenu: some View {
        Menu {
            ForEach(Self.speedOptions, id: \.self) { speed in
                Button {
                    playback.rate = speed
                } label: {
                    if abs(playback.rate - speed) < 0.001 {
                        Label(Self.speedLabel(speed), systemImage: "checkmark")
                    } else {
                        Text(Self.speedLabel(speed))
                    }
                }
            }
        } label: {
            Label(Self.speedLabel(playback.rate), systemImage: "speedometer")
        }
    }

    @ViewBuilder
    private var navigationMenu: some View {
        if playback.chapters.count > 1 {
            Menu {
                ForEach(playback.chapters) { chapter in
                    Button(chapter.title) {
                        playback.seek(to: chapter.start)
                    }
                }
            } label: {
                Label("Chapters", systemImage: "list.bullet")
            }
        } else if playback.parts.count > 1 {
            Menu {
                ForEach(playback.parts) { part in
                    Button {
                        playback.selectPart(at: part.id)
                    } label: {
                        if part.id == playback.currentPartIndex {
                            Label(part.title, systemImage: "checkmark")
                        } else {
                            Text(part.title)
                        }
                    }
                }
            } label: {
                Label("Parts", systemImage: "list.bullet")
            }
        }
    }

    private static func speedLabel(_ speed: Double) -> String {
        speed.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(speed))x" : String(format: "%.2gx", speed)
    }

    private static func format(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        let minutes = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", minutes, secs)
    }
}

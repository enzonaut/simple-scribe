import AVFoundation
import Foundation
import MediaPlayer
import Observation
import os
import SimpleScribeCore

/// The single owner of audiobook playback for the whole app: one `AVAudioSession`, one
/// `AVQueuePlayer`, wired once to the lock screen (`MPNowPlayingInfoCenter`/
/// `MPRemoteCommandCenter`). Created once in `SimpleScribeApp` and threaded down through
/// `BookDestination` like `LibraryStore`/`ImportCoordinator` -- being one long-lived
/// instance (not one per player screen) is what makes "opening a second audiobook stops
/// the first" (plan edge case) fall out for free: `load(_:)` on an already-loaded
/// different book tears the old one down before starting the new one.
///
/// An orchestrator, not a doer: the direct work of building a part list, reading chapter
/// metadata, coding a locator, and persisting per-book speed all live in dedicated
/// single-purpose helpers (`PartListBuilder`, `ChapterListLoader`, `PlaybackLocatorCoding`,
/// `PlaybackSpeedStore`, `NowPlayingInfoBuilder`); this class coordinates them around one
/// loaded book's playback lifecycle.
@MainActor
@Observable
final class PlaybackService {
    private static let log = Logger(subsystem: "com.simplescribe.app", category: "playback")
    private static let periodicTickInterval = CMTime(seconds: 1, preferredTimescale: 10)
    private static let skipInterval: TimeInterval = 15

    private(set) var loadedBook: Book?
    private(set) var isPlaying = false
    private(set) var parts: [PlaybackPart] = []
    private(set) var chapters: [PlaybackChapter] = []
    private(set) var currentPartIndex = 0
    private(set) var currentTime: TimeInterval = 0
    private(set) var totalDuration: TimeInterval = 0
    private(set) var position: PositionState = .start
    private(set) var loadError: ReaderLoadError?

    /// Live speed, clamped and persisted per book (DW-5.2). Setting it while a part is
    /// loaded applies immediately to the player, not just the next `play()`.
    var rate: Double {
        get { rawRate }
        set {
            rawRate = newValue.clamped(to: PlaybackSpeedStore.rateRange)
            if let loadedBook { speedStore.setRate(rawRate, for: loadedBook) }
            if isPlaying { player?.rate = Float(rawRate) }
            updateNowPlayingInfo()
        }
    }

    /// The chapter containing `currentTime`, or `nil` before a single-file book's chapter
    /// list has finished loading (or for a multi-part book, which has none -- its
    /// navigation unit is `parts` instead).
    var currentChapter: PlaybackChapter? {
        chapters.last { $0.start <= currentTime }
    }

    private let store: LibraryStore
    private let speedStore: PlaybackSpeedStore
    private var rawRate = PlaybackSpeedStore.defaultRate

    private var player: AVQueuePlayer?
    private var autosaver: PositionAutosaver?
    private var partDurations: [TimeInterval] = []
    private var pendingResumeOffset: TimeInterval = 0
    private var timeObserverToken: Any?
    private var currentItemObservation: NSKeyValueObservation?
    // Same isolation reasoning as `notificationTokens` below: only touched from
    // `observeEndOfQueue`/`teardown` (MainActor) and `deinit` (nonisolated).
    @ObservationIgnored private nonisolated(unsafe) var endOfQueueToken: NSObjectProtocol?
    // `@ObservationIgnored` keeps this a plain stored property (the @Observable macro would
    // otherwise wrap it in accessors, where isolation attributes have no effect).
    // `nonisolated(unsafe)`: only touched from `init` (MainActor) and `deinit` (always
    // nonisolated, even on a MainActor class -- there is no actor to hop to once the
    // instance is being torn down). `NSObjectProtocol` observer tokens are safe to pass to
    // `NotificationCenter.removeObserver` from any context.
    @ObservationIgnored private nonisolated(unsafe) var notificationTokens: [NSObjectProtocol] = []

    init(store: LibraryStore, speedStore: PlaybackSpeedStore = PlaybackSpeedStore()) {
        self.store = store
        self.speedStore = speedStore
        configureAudioSessionCategory()
        configureRemoteCommands()
        observeSystemNotifications()
    }

    deinit {
        notificationTokens.forEach { NotificationCenter.default.removeObserver($0) }
        if let endOfQueueToken { NotificationCenter.default.removeObserver(endOfQueueToken) }
    }

    // MARK: - Loading (DW-5.1 parts/chapters, DW-5.3 resume)

    /// Loads `book` for playback. If a *different* book is already loaded, its playback is
    /// stopped and its position flushed first (plan edge case: opening a second audiobook
    /// stops the first). Loading the already-loaded book is a no-op.
    func load(_ book: Book) {
        if let loadedBook {
            guard loadedBook.id != book.id else { return }
            teardown(flushPosition: true)
        }

        loadedBook = book
        loadError = nil
        chapters = []
        currentTime = 0
        totalDuration = 0
        partDurations = []

        let resolvedParts = PartListBuilder.parts(for: book)
        guard !resolvedParts.isEmpty else {
            loadError = .fileMissing
            loadedBook = nil
            return
        }
        parts = resolvedParts
        rawRate = speedStore.rate(for: book)
        autosaver = PositionAutosaver(book: book, store: store)

        let locator = PlaybackLocatorCoding.decode(book.position.locator)
        let startPartIndex = locator.map { min(max($0.partIndex, 0), resolvedParts.count - 1) } ?? 0
        pendingResumeOffset = locator?.offset ?? 0
        currentPartIndex = startPartIndex
        position = book.position

        let items = resolvedParts[startPartIndex...].map { AVPlayerItem(url: $0.url) }
        let queue = AVQueuePlayer(items: items)
        queue.rate = 0
        player = queue
        observeCurrentItem(of: queue)
        addPeriodicTimeObserver(to: queue)
        if let lastItem = items.last { observeEndOfQueue(lastItem) }

        Task { [resolvedParts, startPartIndex] in
            await loadDurationsAndChapters(resolvedParts: resolvedParts, singleFileFallbackIndex: startPartIndex)
        }
    }

    private func loadDurationsAndChapters(resolvedParts: [PlaybackPart], singleFileFallbackIndex: Int) async {
        var durations: [TimeInterval] = []
        for part in resolvedParts {
            let asset = AVURLAsset(url: part.url)
            let raw = (try? await asset.load(.duration))?.seconds ?? 0
            durations.append(raw.isFinite ? raw : 0)
        }
        guard loadedBook != nil, parts.map(\.url) == resolvedParts.map(\.url) else { return } // superseded by a newer load()

        partDurations = durations
        totalDuration = durations.reduce(0, +)

        if resolvedParts.count == 1 {
            chapters = await ChapterListLoader.load(from: AVURLAsset(url: resolvedParts[0].url))
        }

        if pendingResumeOffset > 0, let item = player?.currentItem {
            let clamped = min(pendingResumeOffset, durations[safe: singleFileFallbackIndex] ?? pendingResumeOffset)
            await item.seek(to: CMTime(seconds: clamped, preferredTimescale: 600))
            currentTime = clamped
        }
        pendingResumeOffset = 0
        recomputePosition()
        updateNowPlayingInfo()
    }

    // MARK: - Transport

    func play() {
        guard let player else { return }
        configureAudioSessionActive(true)
        player.rate = Float(rawRate)
        isPlaying = true
        updateNowPlayingInfo()
    }

    /// Pauses and immediately (not debounced) persists the current position -- pause is one
    /// of the plan's three "position saved on" triggers, alongside interruption and the
    /// periodic tick (DW-5.5).
    func pause() {
        player?.pause()
        isPlaying = false
        if let autosaver {
            recomputePosition()
            autosaver.flush(position)
        }
        updateNowPlayingInfo()
    }

    /// Seeks within the current part, clamped to its bounds. Before the real duration has
    /// loaded (`currentPartDuration == 0`), only the lower bound is enforced -- clamping to
    /// an unknown upper bound of 0 would silently discard every seek.
    func seek(to time: TimeInterval) {
        guard let item = player?.currentItem else { return }
        let upperBound = currentPartDuration > 0 ? currentPartDuration : .greatestFiniteMagnitude
        let clamped = time.clamped(to: 0...upperBound)
        item.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), completionHandler: nil)
        currentTime = clamped
        recomputePosition()
        autosaver?.schedule(position)
        updateNowPlayingInfo()
    }

    /// Skips by `seconds` (positive or negative) within the current part (plan: "skip
    /// buttons are +/-15s"). Crossing a part boundary happens naturally during playback via
    /// `AVQueuePlayer`'s own item advance, not via this button -- clamped here to the
    /// current part's bounds.
    func skip(by seconds: TimeInterval) {
        seek(to: currentTime + seconds)
    }

    func selectPart(at index: Int) {
        guard parts.indices.contains(index) else { return }
        guard let player else { return }
        let wasPlaying = isPlaying
        let items = parts[index...].map { AVPlayerItem(url: $0.url) }
        player.removeAllItems()
        for item in items { player.insert(item, after: nil) }
        currentPartIndex = index
        currentTime = 0
        observeCurrentItem(of: player)
        if let lastItem = items.last { observeEndOfQueue(lastItem) }
        recomputePosition()
        autosaver?.schedule(position)
        updateNowPlayingInfo()
        if wasPlaying { player.rate = Float(rawRate) }
    }

    // MARK: - Remote command handlers (DW-5.4) -- called by MPRemoteCommandCenter targets,
    // and directly by tests, so the play/pause/skip *behavior* is verifiable without a real
    // lock screen.

    @discardableResult
    func handlePlayCommand() -> MPRemoteCommandHandlerStatus {
        guard player != nil else { return .noActionableNowPlayingItem }
        play()
        return .success
    }

    @discardableResult
    func handlePauseCommand() -> MPRemoteCommandHandlerStatus {
        guard player != nil else { return .noActionableNowPlayingItem }
        pause()
        return .success
    }

    @discardableResult
    func handleSkipForwardCommand() -> MPRemoteCommandHandlerStatus {
        guard player != nil else { return .noActionableNowPlayingItem }
        skip(by: Self.skipInterval)
        return .success
    }

    @discardableResult
    func handleSkipBackwardCommand() -> MPRemoteCommandHandlerStatus {
        guard player != nil else { return .noActionableNowPlayingItem }
        skip(by: -Self.skipInterval)
        return .success
    }

    // MARK: - System notifications (DW-5.5)

    /// An interruption (phone call, Siri, another app) beginning pauses and preserves
    /// position; the plan only requires pausing, not auto-resuming when it ends.
    func handleInterruption(type: AVAudioSession.InterruptionType) {
        guard type == .began, isPlaying else { return }
        pause()
    }

    /// A route change that makes the current output unavailable (unplugging headphones,
    /// the plan's named edge case) pauses; other reasons (e.g. a new device becoming
    /// available) are left alone.
    func handleRouteChange(reason: AVAudioSession.RouteChangeReason) {
        guard reason == .oldDeviceUnavailable, isPlaying else { return }
        pause()
    }

    /// The current part's duration, or `0` while it hasn't finished loading yet -- the
    /// scrubber's upper bound.
    var currentPartDuration: TimeInterval {
        partDurations[safe: currentPartIndex] ?? 0
    }

    // MARK: - Private

    private func recomputePosition() {
        let elapsedBeforeCurrentPart = partDurations.prefix(currentPartIndex).reduce(0, +)
        let elapsed = elapsedBeforeCurrentPart + currentTime
        let progress = totalDuration > 0 ? (elapsed / totalDuration).clamped(to: 0...1) : 0
        let locator = PlaybackLocatorCoding.encode(PlaybackLocator(partIndex: currentPartIndex, offset: currentTime))
        position = PositionState(locator: locator, progress: progress)
    }

    private func observeCurrentItem(of player: AVQueuePlayer) {
        currentItemObservation = player.observe(\.currentItem, options: [.new]) { [weak self] player, _ in
            Task { @MainActor in
                self?.handleCurrentItemChanged(player.currentItem)
            }
        }
    }

    /// Fires when `AVQueuePlayer` auto-advances to the next queued item (DW-5.1: "part
    /// boundary auto-advances seamlessly") or exhausts its queue (book finished). Not
    /// `private` -- `PlaybackServiceTests` calls it directly to prove the auto-advance
    /// bookkeeping deterministically, the same way it drives `handleInterruption`/
    /// `handleRouteChange` instead of dispatching a real system notification.
    func handleCurrentItemChanged(_ item: AVPlayerItem?) {
        guard let item, let url = (item.asset as? AVURLAsset)?.url,
              let index = parts.firstIndex(where: { $0.url == url }) else {
            if item == nil { // queue exhausted -- book finished
                isPlaying = false
                if let autosaver { autosaver.flush(position) }
            }
            return
        }
        currentPartIndex = index
        currentTime = 0
        recomputePosition()
        autosaver?.schedule(position)
        updateNowPlayingInfo()
    }

    /// Observes `AVPlayerItemDidPlayToEndTimeNotification` for `lastItem` -- the last
    /// item in the current queue -- and replaces any previous such observation.
    ///
    /// `handleCurrentItemChanged(nil)` above (the KVO `currentItem` transition) was
    /// found, live, to leave `isPlaying` stuck `true` in the foreground when a book's
    /// last part finished playing normally: after a *backgrounded* completion the same
    /// path reset it correctly, but in the foreground the transition either arrived too
    /// late or not at all before the UI was inspected. `AVPlayerItemDidPlayToEndTime`
    /// fires deterministically the instant the item itself finishes, independent of
    /// whatever `AVQueuePlayer` does with `currentItem` afterward, so it resets the
    /// state directly instead of waiting on that KVO transition. Kept alongside the
    /// existing KVO path rather than replacing it (harmless if both fire).
    private func observeEndOfQueue(_ lastItem: AVPlayerItem) {
        if let endOfQueueToken { NotificationCenter.default.removeObserver(endOfQueueToken) }
        endOfQueueToken = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: lastItem, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleLastPartDidFinish() }
        }
    }

    /// Not `private` for the same reason as `handleCurrentItemChanged`: driven directly
    /// in tests the way the real `AVPlayerItemDidPlayToEndTime` notification would.
    func handleLastPartDidFinish() {
        isPlaying = false
        if let autosaver {
            recomputePosition()
            autosaver.flush(position)
        }
        updateNowPlayingInfo()
    }

    private func addPeriodicTimeObserver(to player: AVQueuePlayer) {
        removePeriodicTimeObserver()
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: Self.periodicTickInterval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self, self.pendingResumeOffset == 0 else { return } // don't fight the resume seek
                let seconds = time.seconds
                guard seconds.isFinite else { return }
                self.currentTime = seconds
                self.recomputePosition()
                self.autosaver?.schedule(self.position)
                self.updateNowPlayingElapsedTime()
            }
        }
    }

    private func removePeriodicTimeObserver() {
        if let timeObserverToken, let player {
            player.removeTimeObserver(timeObserverToken)
        }
        timeObserverToken = nil
    }

    private func teardown(flushPosition: Bool) {
        if flushPosition, let autosaver {
            recomputePosition()
            autosaver.flush(position)
        }
        player?.pause()
        removePeriodicTimeObserver()
        currentItemObservation = nil
        if let endOfQueueToken { NotificationCenter.default.removeObserver(endOfQueueToken) }
        endOfQueueToken = nil
        player = nil
        autosaver = nil
        isPlaying = false
        parts = []
        chapters = []
        currentPartIndex = 0
        currentTime = 0
        totalDuration = 0
        partDurations = []
        pendingResumeOffset = 0
    }

    private func configureAudioSessionCategory() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
    }

    private func configureAudioSessionActive(_ active: Bool) {
        try? AVAudioSession.sharedInstance().setActive(active)
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in self?.handlePlayCommand() ?? .noActionableNowPlayingItem }
        center.pauseCommand.addTarget { [weak self] _ in self?.handlePauseCommand() ?? .noActionableNowPlayingItem }
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: Self.skipInterval)]
        center.skipForwardCommand.addTarget { [weak self] _ in self?.handleSkipForwardCommand() ?? .noActionableNowPlayingItem }
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: Self.skipInterval)]
        center.skipBackwardCommand.addTarget { [weak self] _ in self?.handleSkipBackwardCommand() ?? .noActionableNowPlayingItem }
        Self.log.notice("PLAYBACK_REMOTE_COMMANDS_CONFIGURED")
    }

    private func observeSystemNotifications() {
        let center = NotificationCenter.default
        notificationTokens.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            guard let self,
                  let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor in self.handleInterruption(type: type) }
        })
        notificationTokens.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] notification in
            guard let self,
                  let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            Task { @MainActor in self.handleRouteChange(reason: reason) }
        })
    }

    private func updateNowPlayingInfo() {
        guard let loadedBook else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = NowPlayingInfoBuilder.info(
            book: loadedBook,
            chapter: currentChapter,
            elapsedInPart: currentTime,
            partDuration: currentPartDuration.isFinite ? currentPartDuration : 0,
            rate: rawRate,
            isPlaying: isPlaying
        )
        Self.log.notice("PLAYBACK_NOWPLAYING_UPDATED title=\(loadedBook.title, privacy: .public) playing=\(self.isPlaying, privacy: .public)")
    }

    private func updateNowPlayingElapsedTime() {
        guard var info = MPNowPlayingInfoCenter.default().nowPlayingInfo else { return }
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

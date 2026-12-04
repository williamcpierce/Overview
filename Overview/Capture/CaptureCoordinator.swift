/*
 Capture/CaptureCoordinator.swift
 Overview

 One preview's capture: starts and stops its stream, replaces a stream that
 fails, follows the source's size, title and focus, and passes frames and audio
 levels on.
*/

import Combine
import Defaults
import ScreenCaptureKit
import SwiftUI

@MainActor
final class CaptureCoordinator: ObservableObject {
    typealias StreamSource = () async throws -> AsyncThrowingStream<CapturedFrame, Error>

    // Published State
    /// The size of the latest frame. It changes far less often than the frames do.
    @Published private(set) var frameSize: CGSize?
    @Published private(set) var isCapturing: Bool = false
    /// True while the frame rate is 0: there is no frame, but `isCapturing` stays
    /// true, so the preview stays open. The stream is closed, unless the audio
    /// meter needs its sound (`isListening`).
    @Published private(set) var isPaused: Bool = false
    @Published private(set) var isSourceAppFocused: Bool = false
    @Published private(set) var isSourceWindowFocused: Bool = false
    @Published private(set) var isSourceMinimized: Bool = false
    @Published private(set) var sourceWindowTitle: String?
    @Published private(set) var sourceApplicationTitle: String?
    @Published var selectedSource: SCWindow? {
        didSet {
            sourceWindowTitle = selectedSource?.title
            synchronizeSourceTitle(from: sourceManager.sourceTitles)
            sourceApplicationTitle = selectedSource?.owningApplication?.applicationName
            synchronizeFocusState()
            synchronizeMinimizedState(from: sourceManager.minimizedSources)
        }
    }

    /// The latest frame. Not published: anything observing this coordinator would
    /// be redrawn for every frame. The view that draws frames subscribes to `frames`.
    private(set) var capturedFrame: CapturedFrame? {
        didSet {
            frames.send(capturedFrame)
            if frameSize != capturedFrame?.size {
                frameSize = capturedFrame?.size
            }
        }
    }

    /// Every frame as it arrives, and nil when the capture stops.
    let frames = PassthroughSubject<CapturedFrame?, Never>()

    /// The source application's sound while the audio meter is on: each band's
    /// level, low to high, from 0 to 1, for each buffer that is not silent. Not
    /// published, for the same reason as frames.
    let audioLevels = PassthroughSubject<[Float], Never>()

    // Dependencies
    private let sourceManager: SourceManager
    private let captureEngine = CaptureEngine()
    private let captureServices: CaptureServices = CaptureServices.shared
    private let logger = AppLogger.capture

    /// True while paused with a stream kept open only for the audio meter. Its
    /// frames are dropped. Not published: nothing on screen depends on it.
    private(set) var isListening: Bool = false

    /// Whether a stream is open, which a paused preview has only while listening.
    var hasOpenStream: Bool { captureEngine.stream != nil }

    /// While listening, the stream asks for as little picture as it can: a frame a
    /// minute at most, of a few pixels. A stream cannot capture sound alone.
    nonisolated static let listeningFrameRate: Double = 1.0 / 60
    nonisolated static let listeningSize = CGSize(width: 16, height: 16)

    // Private State
    private var activeFrameProcessingTask: Task<Void, Never>?
    /// The size the stream was last configured with, in pixels.
    private var configuredSize: CGSize?
    /// The preview's content in pixels, as its window last reported it.
    private var previewPixelSize: CGSize?
    private var previewResizeTask: Task<Void, Never>?
    /// How long a preview's size must hold before the stream follows it, so that
    /// dragging its edge does not reconfigure the stream many times a second.
    private let previewResizeDelay: UInt64
    private var isPreviewHidden: Bool = false
    private var recoveryAttempts: Int = 0
    private var isStarting: Bool = false
    /// Raised by every stop, so that a start still in progress knows to give up.
    private var stopCount: Int = 0
    /// The wait before each attempt to replace a failed stream, in multiples of
    /// `recoveryDelay`. macOS can take a few seconds to offer a window again, for
    /// instance after a game changes display mode. From PR #409 by @madejusz.
    private let recoveryBackoff: [UInt64] = [1, 2, 5]
    private let recoveryDelay: UInt64
    /// How long a stream must have run for its failure to start the recovery
    /// attempts afresh. A stream that fails sooner counts as a failed attempt, so
    /// one that keeps failing is not reopened forever. Frames are no guide: a still
    /// window sends none.
    private let healthyStreamDuration: TimeInterval
    private let streamSource: StreamSource?
    private var subscriptions = Set<AnyCancellable>()

    /// The parameters after `sourceManager` let tests use a stand-in stream and
    /// shorter waits.
    init(
        sourceManager: SourceManager,
        streamSource: StreamSource? = nil,
        recoveryDelay: UInt64 = 1_000_000_000,
        healthyStreamDuration: TimeInterval = 5,
        previewResizeDelay: UInt64 = 300_000_000
    ) {
        self.sourceManager = sourceManager
        self.streamSource = streamSource
        self.recoveryDelay = recoveryDelay
        self.healthyStreamDuration = healthyStreamDuration
        self.previewResizeDelay = previewResizeDelay
        captureEngine.onAudioLevels = { [weak self] levels in self?.audioLevels.send(levels) }
        setupSubscriptions()
    }

    // MARK: - Public Interface

    func startCapture() async throws {
        guard !isCapturing, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        let stopCountAtStart = stopCount
        recoveryAttempts = 0
        if isPaused { isPaused = false }
        isListening = false
        let stream = try await openStream()

        // The preview may have been closed while the stream was opening.
        guard stopCount == stopCountAtStart else {
            await captureEngine.stopCapture()
            return
        }
        processFrames(from: stream)

        isCapturing = true
        logger.info("Capture started: '\(selectedSource?.title ?? "Untitled")'")
    }

    /// - Note: `streamSource` stands in for screen capture in tests.
    /// `listening` opens the stream with the least picture it can ask for. It is
    /// passed, not read from `isPaused`, because a preview resuming from 0 FPS is
    /// still paused while its stream opens, and needs its own size and rate.
    private func openStream(listening: Bool = false) async throws
        -> AsyncThrowingStream<CapturedFrame, Error>
    {
        if let streamSource {
            return try await streamSource()
        }

        guard let source: SCWindow = selectedSource else {
            logger.error("Capture failed: No source window selected")
            throw CaptureError.noSourceSelected
        }

        logger.debug("Starting capture for source window: '\(source.title ?? "Untitled")'")

        let size = Self.streamSize(
            source: latestSize(of: source) ?? source.frame.size, preview: previewPixelSize)
        configuredSize = size

        return try await captureServices.startCapture(
            source: source,
            capturesAudio: capturesAudio,
            engine: captureEngine,
            frameRate: listening ? Self.listeningFrameRate : Self.streamFrameRate(for: frameRate),
            size: listening ? Self.listeningSize : size
        )
    }

    func stopCapture() async {
        stopCount += 1
        previewResizeTask?.cancel()
        if isPaused { isPaused = false }
        isListening = false
        guard isCapturing else { return }

        activeFrameProcessingTask?.cancel()
        activeFrameProcessingTask = nil

        await captureEngine.stopCapture()

        isCapturing = false
        capturedFrame = nil
        logger.debug("Capture stopped")
    }

    /// Follows the frame rate and the audio meter being changed.
    func updateStreamConfiguration() async {
        guard isCapturing, selectedSource != nil else { return }
        logger.debug("Updating stream configuration: frameRate=\(frameRate)")

        if frameRate == 0 {
            if isPaused {
                await followAudioMeterWhilePaused()
            } else {
                await pauseStream()
            }
            return
        }
        if isPaused {
            await resumeStream()
            return
        }
        await reconfigureStream()
    }

    /// Applies the current settings to the open stream: the preview's, or while
    /// listening, the least picture a stream can ask for.
    private func reconfigureStream() async {
        guard let source: SCWindow = selectedSource else { return }
        do {
            try await captureServices.updateStreamConfiguration(
                source: source,
                capturesAudio: capturesAudio,
                stream: captureEngine.stream,
                frameRate: isListening
                    ? Self.listeningFrameRate : Self.streamFrameRate(for: frameRate),
                size: isListening
                    ? Self.listeningSize
                    : configuredSize
                        ?? Self.streamSize(source: source.frame.size, preview: previewPixelSize)
            )
            logger.info("Stream configuration updated successfully")
        } catch {
            logger.logError(error, context: "Failed to update stream configuration")
        }
    }

    /// The chosen frame rate, or at most 1 while the preview is slowed. 0 means no
    /// capture: the preview shows no frame.
    var frameRate: Double {
        Self.frameRate(
            chosen: Defaults[.captureFrameRate],
            isSlowed: Self.isSlowed(
                isHidden: isPreviewHidden, slowsHidden: Defaults[.slowHiddenPreviews],
                isFocused: isSourceWindowFocused, slowsFocused: Defaults[.slowFocusedPreviews]))
    }

    nonisolated static func frameRate(chosen: Double, isSlowed: Bool) -> Double {
        isSlowed ? min(1, chosen) : chosen
    }

    /// A preview is slowed while it is hidden, or while its source is the window
    /// in use and so in front of the user (issue #151), if the settings ask for it.
    nonisolated static func isSlowed(
        isHidden: Bool, slowsHidden: Bool, isFocused: Bool, slowsFocused: Bool
    ) -> Bool {
        (isHidden && slowsHidden) || (isFocused && slowsFocused)
    }

    /// A stream cannot run at 0, so it is closed instead, and a stream that has
    /// to open to fetch the first frame runs at 1.
    nonisolated static func streamFrameRate(for frameRate: Double) -> Double {
        max(1, frameRate)
    }

    /// Shows no frame, but keeps the preview. The stream is closed, unless the audio
    /// meter is on: then it stays open for its sound, asking for as little picture
    /// as it can.
    private func pauseStream() async {
        guard !isPaused else { return }
        isPaused = true
        capturedFrame = nil
        previewResizeTask?.cancel()
        if capturesAudio {
            isListening = true
            await reconfigureStream()
            logger.info("Capture paused at 0 FPS, listening for the audio meter")
        } else {
            await closeStream()
            logger.info("Capture paused at 0 FPS")
        }
    }

    private func closeStream() async {
        isListening = false
        activeFrameProcessingTask?.cancel()
        activeFrameProcessingTask = nil
        await captureEngine.stopCapture()
    }

    /// Opens or closes a paused preview's stream as the audio meter is switched on
    /// or off, so that there is no capture at 0 FPS without it.
    private func followAudioMeterWhilePaused() async {
        guard capturesAudio != isListening else { return }
        guard capturesAudio else {
            await closeStream()
            logger.info("Stopped listening at 0 FPS")
            return
        }

        let stopCountAtStart = stopCount
        do {
            // Opened with the listening settings, since the preview is paused.
            let stream = try await openStream(listening: true)
            guard stopCount == stopCountAtStart, isCapturing, isPaused else {
                await captureEngine.stopCapture()
                return
            }
            isListening = true
            processFrames(from: stream)
            logger.info("Listening at 0 FPS for the audio meter")
        } catch {
            logger.logError(error, context: "Failed to listen at 0 FPS")
        }
    }

    private func resumeStream() async {
        guard isPaused else { return }
        if isListening, let source = selectedSource {
            // The stream is open: it needs only the preview's settings again, at a
            // size for the source as it is now.
            isPaused = false
            isListening = false
            configuredSize = Self.streamSize(
                source: latestSize(of: source) ?? source.frame.size, preview: previewPixelSize)
            await reconfigureStream()
            logger.info("Capture resumed")
            return
        }
        let stopCountAtResume = stopCount
        do {
            let stream = try await openStream()
            guard stopCount == stopCountAtResume, isCapturing else {
                await captureEngine.stopCapture()
                return
            }
            isPaused = false
            processFrames(from: stream)
            logger.info("Capture resumed")
        } catch {
            logger.logError(error, context: "Failed to resume capture")
            isPaused = false
            await recoverFromError()
        }
    }

    /// Audio is captured only to draw the audio meter.
    var capturesAudio: Bool { Defaults[.audioMeterEnabled] }

    func setPreviewHidden(_ hidden: Bool) {
        let previousRate = frameRate
        isPreviewHidden = hidden

        if frameRate != previousRate {
            Task { await updateStreamConfiguration() }
        }
    }

    /// Called by the preview's window when its size or display changes. The
    /// stream follows once the size has held for a moment.
    func setPreviewPixelSize(_ size: CGSize) {
        guard size != previewPixelSize else { return }
        previewPixelSize = size

        previewResizeTask?.cancel()
        guard isCapturing else { return }
        previewResizeTask = Task { [weak self, previewResizeDelay] in
            try? await Task.sleep(nanoseconds: previewResizeDelay)
            guard !Task.isCancelled else { return }
            self?.resizeStream()
        }
    }

    func focusSource() {
        guard let source: SCWindow = selectedSource else { return }
        logger.debug("Focusing source window: '\(source.title ?? "Untitled")'")
        sourceManager.focusSource(source)
    }

    func sourceWindowState() async -> SourceWindowState? {
        guard let source: SCWindow = selectedSource else { return nil }
        return await sourceManager.state(of: source)
    }

    func performSourceAction(_ action: SourceWindowAction) {
        guard let source: SCWindow = selectedSource else { return }
        sourceManager.perform(action, on: source)
    }

    // MARK: - Frame Processing

    private func processFrames(from stream: AsyncThrowingStream<CapturedFrame, Error>) {
        activeFrameProcessingTask?.cancel()

        let openedAt = Date()
        activeFrameProcessingTask = Task { @MainActor in
            // The settings are read once, not for every frame of every preview. A
            // later change to 0 FPS reaches the stream through
            // `updateStreamConfiguration`, which pauses it.
            var checkedFirstFrame = false
            do {
                for try await frame in stream {
                    if Task.isCancelled { break }
                    // A stream kept open at 0 FPS is there only for its sound.
                    if isPaused { continue }

                    self.capturedFrame = frame

                    // A capture that starts at 0 FPS needs only its first frame.
                    if !checkedFirstFrame {
                        checkedFirstFrame = true
                        if frameRate == 0 {
                            await pauseStream()
                            if !isListening { break }
                        }
                    }
                }

                if !Task.isCancelled {
                    logger.debug("Stream ended normally")
                    isCapturing = false
                }

            } catch let error as SCStreamError {
                renewAttemptsIfHealthy(openedAt: openedAt)
                await handleStreamError(error)

            } catch {
                logger.warning("Capture ended with error: \(error.localizedDescription)")
                renewAttemptsIfHealthy(openedAt: openedAt)

                if isCapturing {
                    await recoverFromError()
                }
            }
        }
    }

    /// A stream that ran for a while before failing was a success, so the next
    /// failure starts the attempts afresh.
    private func renewAttemptsIfHealthy(openedAt: Date) {
        if Date().timeIntervalSince(openedAt) >= healthyStreamDuration {
            recoveryAttempts = 0
        }
    }

    private func handleStreamError(_ error: SCStreamError) async {
        let errorDescription = error.localizedDescription

        if error.code.isFatal {
            logger.logError(error, context: "Fatal stream error: \(errorDescription)")
            await stopCapture()
        } else {
            logger.warning("Recoverable stream error: \(errorDescription)")
            await recoverFromError()
        }
    }

    /// Replaces a failed stream. `isCapturing` stays true meanwhile, so the preview
    /// neither returns to the source list nor closes while there is still hope.
    private func recoverFromError() async {
        // A paused preview has a stream to replace only while listening.
        guard isCapturing, !isPaused || isListening else { return }

        guard recoveryAttempts < recoveryBackoff.count else {
            logger.warning("Giving up on the capture after \(recoveryAttempts) attempts")
            await stopCapture()
            return
        }
        let delay = recoveryDelay * recoveryBackoff[recoveryAttempts]
        recoveryAttempts += 1
        logger.info("Attempting to recover from capture error: attempt \(recoveryAttempts)")

        try? await Task.sleep(nanoseconds: delay)

        // Stopping the capture cancels this task.
        guard !Task.isCancelled, isCapturing else { return }
        await captureEngine.stopCapture()
        await reacquireSource()

        do {
            // A paused preview is recovered only while listening.
            let stream = try await openStream(listening: isPaused)
            guard !Task.isCancelled, isCapturing else {
                await captureEngine.stopCapture()
                return
            }
            processFrames(from: stream)
        } catch {
            logger.logError(error, context: "Failed to recover from capture error")
            await recoverFromError()
        }
    }

    /// Looks the source up again before a new stream is opened, since its window
    /// may have been replaced, for instance when a game switches to full screen.
    /// From PR #409 by @madejusz. If it is not listed, the old window is tried.
    func reacquireSource() async {
        guard let current = selectedSource,
            let windows = try? await sourceManager.filteredSources(),
            !Task.isCancelled
        else { return }

        guard let found = Self.replacement(for: current, in: windows) else {
            logger.info("The source is not listed; trying the same window again")
            return
        }
        if found.windowID != current.windowID {
            logger.info("The source window was replaced; following the new one")
        }
        // A fresh description also carries the window's current size.
        selectedSource = found
    }

    /// The same window if it is still there, otherwise the one a saved source
    /// would choose: same application, then title.
    nonisolated static func replacement<Candidate: IdentifiableWindow>(
        for current: some IdentifiableWindow, in candidates: [Candidate]
    ) -> Candidate? {
        candidates.first { $0.windowID == current.windowID }
            ?? SavedSource(current)?.match(in: candidates)
    }

    // MARK: - State Synchronization

    private func setupSubscriptions() {
        // Published before the value changes, so read the new value on the next turn.
        sourceManager.$focusedProcessId
            .sink { [weak self] _ in Task { self?.synchronizeFocusState() } }
            .store(in: &subscriptions)

        sourceManager.$focusedWindowId
            .sink { [weak self] _ in Task { self?.synchronizeFocusState() } }
            .store(in: &subscriptions)

        sourceManager.$minimizedSources
            .sink { [weak self] minimized in self?.synchronizeMinimizedState(from: minimized) }
            .store(in: &subscriptions)

        sourceManager.$sourceTitles
            .sink { [weak self] titles in self?.synchronizeSourceTitle(from: titles) }
            .store(in: &subscriptions)

        sourceManager.$sourceSizes
            .sink { [weak self] sizes in self?.followSourceSize(in: sizes) }
            .store(in: &subscriptions)
    }

    /// The size to reconfigure the stream to, or nil if it can stay as it is.
    static func newStreamSize(configured: CGSize?, latest: CGSize?) -> CGSize? {
        guard let configured, let latest, latest.width >= 1, latest.height >= 1,
            abs(latest.width - configured.width) >= 2 || abs(latest.height - configured.height) >= 2
        else { return nil }

        return latest
    }

    private func latestSize(
        of source: SCWindow, in sizes: [SourceManager.SourceID: CGSize]? = nil
    ) -> CGSize? {
        guard let processID = source.owningApplication?.processID else { return nil }
        let sourceID = SourceManager.SourceID(processID: processID, windowID: source.windowID)
        return (sizes ?? sourceManager.sourceSizes)[sourceID]
    }

    /// The size to capture a source at: no more pixels than the preview shows,
    /// in the source's own shape, so that the preview looks as it would at full
    /// size. Never larger than the source in points, which was the size used
    /// before v1.3.1, and the source's size while the preview's is unknown.
    static func streamSize(source: CGSize, preview: CGSize?) -> CGSize {
        guard source.width >= 1, source.height >= 1, let preview,
            preview.width >= 1, preview.height >= 1
        else { return source }

        // Large enough to cover the preview in both directions, which matters when
        // its shape is not locked to the source's.
        let scale = min(1, max(preview.width / source.width, preview.height / source.height))
        return CGSize(
            width: max(1, (source.width * scale).rounded()),
            height: max(1, (source.height * scale).rounded()))
    }

    /// A stream keeps the size it started with, so follow the window as it is resized.
    private func followSourceSize(in sizes: [SourceManager.SourceID: CGSize]) {
        guard let source = selectedSource, let size = latestSize(of: source, in: sizes)
        else { return }
        resizeStream(sourceSize: size)
    }

    /// Reconfigures the stream if the source or the preview has changed size enough.
    private func resizeStream(sourceSize: CGSize? = nil) {
        guard isCapturing, !isPaused, let source = selectedSource,
            let size = Self.newStreamSize(
                configured: configuredSize,
                latest: Self.streamSize(
                    source: sourceSize ?? latestSize(of: source) ?? source.frame.size,
                    preview: previewPixelSize))
        else { return }

        configuredSize = size
        Task { await updateStreamConfiguration() }
    }

    // Each value is assigned only when it differs: an assignment redraws the preview
    // even when nothing changed, and these run whenever any window changes.

    private func synchronizeFocusState() {
        let previousRate = frameRate
        defer {
            if frameRate != previousRate, isCapturing {
                Task { await updateStreamConfiguration() }
            }
        }
        let application = selectedSource?.owningApplication
        let windowFocused = Self.isFocused(
            processID: application?.processID, windowID: selectedSource?.windowID,
            focusedProcessID: sourceManager.focusedProcessId,
            focusedWindowID: sourceManager.focusedWindowId)
        let appFocused =
            application != nil && application?.bundleIdentifier == sourceManager.focusedBundleId

        if isSourceWindowFocused != windowFocused {
            isSourceWindowFocused = windowFocused
        }
        if isSourceAppFocused != appFocused {
            isSourceAppFocused = appFocused
        }
    }

    /// Whether a source is the window in use: the exact window where the focused
    /// one is known, otherwise any window of the focused process.
    nonisolated static func isFocused(
        processID: pid_t?, windowID: CGWindowID?, focusedProcessID: pid_t?,
        focusedWindowID: CGWindowID?
    ) -> Bool {
        guard let processID, processID == focusedProcessID else { return false }
        guard let focusedWindowID else { return true }
        return windowID == focusedWindowID
    }

    private func synchronizeMinimizedState(from minimized: Set<SourceManager.SourceID>) {
        let isMinimized =
            selectedSource.flatMap { source in
                source.owningApplication.map {
                    minimized.contains(
                        SourceManager.SourceID(processID: $0.processID, windowID: source.windowID))
                }
            } ?? false

        if isSourceMinimized != isMinimized {
            isSourceMinimized = isMinimized
        }
    }

    private func synchronizeSourceTitle(from titles: [SourceManager.SourceID: String]) {
        guard let source: SCWindow = selectedSource,
            let processID: pid_t = source.owningApplication?.processID
        else { return }

        let sourceID = SourceManager.SourceID(processID: processID, windowID: source.windowID)
        let windowTitle = titles[sourceID] ?? sourceWindowTitle
        let applicationTitle = source.owningApplication?.applicationName
        if sourceWindowTitle != windowTitle {
            sourceWindowTitle = windowTitle
        }
        if sourceApplicationTitle != applicationTitle {
            sourceApplicationTitle = applicationTitle
        }
    }
}

// MARK: - Support Types

enum CaptureError: LocalizedError {
    case noSourceSelected

    var errorDescription: String? {
        switch self {
        case .noSourceSelected:
            return "No source window is selected for capture"
        }
    }
}

extension SCStreamError.Code {
    /// Errors that a new stream would not get past. A stream that macOS stops on its
    /// own (`systemStoppedStream`) is worth reopening.
    var isFatal: Bool {
        switch self {
        case .userDeclined, .missingEntitlements, .userStopped,
            .noCaptureSource, .noWindowList,
            .failedApplicationConnectionInvalid,
            .failedApplicationConnectionInterrupted,
            .failedNoMatchingApplicationContext,
            .internalError:
            return true
        default:
            return false
        }
    }
}

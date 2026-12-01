/*
 Capture/CaptureCoordinator.swift
 Overview

 Created by William Pierce on 9/15/24.

 Manages the lifecycle of each screen capture operation, coordinating source
 window selection, frame processing, and state synchronization.
*/

import Combine
import Defaults
import ScreenCaptureKit
import SwiftUI

@MainActor
final class CaptureCoordinator: ObservableObject {
    typealias StreamSource = () async throws -> AsyncThrowingStream<CapturedFrame, Error>

    // Published State
    @Published private(set) var capturedFrame: CapturedFrame?
    @Published private(set) var isCapturing: Bool = false
    @Published private(set) var isSourceAppFocused: Bool = false
    @Published private(set) var isSourceWindowFocused: Bool = false
    @Published private(set) var sourceWindowTitle: String?
    @Published private(set) var sourceApplicationTitle: String?
    @Published var selectedSource: SCWindow? {
        didSet {
            sourceWindowTitle = selectedSource?.title
            synchronizeSourceTitle(from: sourceManager.sourceTitles)
            sourceApplicationTitle = selectedSource?.owningApplication?.applicationName
            Task { await synchronizeFocusState() }
        }
    }

    // Dependencies
    private var sourceManager: SourceManager
    private let captureEngine = CaptureEngine()
    private let captureServices: CaptureServices = CaptureServices.shared
    private let logger = AppLogger.capture

    // Private State
    private var activeFrameProcessingTask: Task<Void, Never>?
    private var configuredSize: CGSize?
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

    init(
        sourceManager: SourceManager,
        streamSource: StreamSource? = nil,
        recoveryDelay: UInt64 = 1_000_000_000,
        healthyStreamDuration: TimeInterval = 5
    ) {
        self.sourceManager = sourceManager
        self.streamSource = streamSource
        self.recoveryDelay = recoveryDelay
        self.healthyStreamDuration = healthyStreamDuration
        setupSubscriptions()
    }

    // MARK: - Public Interface

    func startCapture() async throws {
        guard !isCapturing, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        let stopCountAtStart = stopCount
        recoveryAttempts = 0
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
    private func openStream() async throws -> AsyncThrowingStream<CapturedFrame, Error> {
        if let streamSource {
            return try await streamSource()
        }

        guard let source: SCWindow = selectedSource else {
            logger.error("Capture failed: No source window selected")
            throw CaptureError.noSourceSelected
        }

        logger.debug("Starting capture for source window: '\(source.title ?? "Untitled")'")

        let size = latestSize(of: source) ?? source.frame.size
        configuredSize = size

        return try await captureServices.startCapture(
            source: source,
            engine: captureEngine,
            frameRate: frameRate,
            size: size
        )
    }

    func stopCapture() async {
        stopCount += 1
        guard isCapturing else { return }

        activeFrameProcessingTask?.cancel()
        activeFrameProcessingTask = nil

        await captureEngine.stopCapture()

        isCapturing = false
        capturedFrame = nil
        logger.debug("Capture stopped")
    }

    func updateStreamConfiguration() async {
        guard isCapturing, let source: SCWindow = selectedSource else { return }
        logger.debug("Updating stream configuration: frameRate=\(frameRate)")

        do {
            try await captureServices.updateStreamConfiguration(
                source: source,
                stream: captureEngine.stream,
                frameRate: frameRate,
                size: configuredSize ?? source.frame.size
            )
            logger.info("Stream configuration updated successfully")
        } catch {
            logger.logError(error, context: "Failed to update stream configuration")
        }
    }

    /// The rate the stream should run at now.
    var frameRate: Double {
        isPreviewHidden && Defaults[.slowHiddenPreviews] ? 1 : Defaults[.captureFrameRate]
    }

    func setPreviewHidden(_ hidden: Bool) {
        let previousRate = frameRate
        isPreviewHidden = hidden

        if frameRate != previousRate {
            Task { await updateStreamConfiguration() }
        }
    }

    func focusSource() {
        guard let source: SCWindow = selectedSource else { return }
        logger.debug("Focusing source window: '\(source.title ?? "Untitled")'")
        sourceManager.focusSource(source)
    }

    // MARK: - Frame Processing

    private func processFrames(from stream: AsyncThrowingStream<CapturedFrame, Error>) {
        activeFrameProcessingTask?.cancel()

        let openedAt = Date()
        activeFrameProcessingTask = Task { @MainActor in
            do {
                for try await frame in stream {
                    if Task.isCancelled { break }

                    self.capturedFrame = frame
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
        guard isCapturing else { return }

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
            let stream = try await openStream()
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
            let windows = try? await sourceManager.getFilteredSources(),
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
        sourceManager.$focusedProcessId
            .sink { [weak self] _ in Task { await self?.synchronizeFocusState() } }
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

    /// A stream keeps the size it started with, so follow the window as it is resized.
    private func followSourceSize(in sizes: [SourceManager.SourceID: CGSize]) {
        guard isCapturing, let source = selectedSource,
            let size = Self.newStreamSize(
                configured: configuredSize, latest: latestSize(of: source, in: sizes))
        else { return }

        configuredSize = size
        Task { await updateStreamConfiguration() }
    }

    private func synchronizeFocusState() async {
        guard let selectedSource: SCWindow = selectedSource else {
            isSourceWindowFocused = false
            return
        }

        let selectedProcessId: pid_t? = selectedSource.owningApplication?.processID
        let selectedBundleId: String? = selectedSource.owningApplication?.bundleIdentifier

        isSourceWindowFocused = selectedProcessId == sourceManager.focusedProcessId
        isSourceAppFocused = selectedBundleId == sourceManager.focusedBundleId
    }

    private func synchronizeSourceTitle(from titles: [SourceManager.SourceID: String]) {
        guard let source: SCWindow = selectedSource,
            let processID: pid_t = source.owningApplication?.processID
        else { return }

        let sourceID = SourceManager.SourceID(processID: processID, windowID: source.windowID)
        sourceWindowTitle = titles[sourceID] ?? sourceWindowTitle
        sourceApplicationTitle = source.owningApplication?.applicationName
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

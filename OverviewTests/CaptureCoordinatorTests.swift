import Combine
import Defaults
import KeyboardShortcuts
import ScreenCaptureKit
import Sparkle
import XCTest

/// What happens when a stream fails, using stand-in streams. Related to the
/// gray and reset previews in issues #414 and #382.
@MainActor
final class CaptureRecoveryTests: OverviewTestCase {
    private let frame = CapturedFrame(
        contentRect: CGRect(x: 0, y: 0, width: 100, height: 50), contentScale: 1,
        scaleFactor: 1, surface: nil)
    /// Not in the fatal list, so a restart is worth trying.
    private let passing = SCStreamError(.attemptToStartStreamState)
    private var streamsOpened = 0

    /// Each stream delivers `frames` frames, then fails with `error` if given one.
    private func coordinator(
        delay: UInt64 = 10_000_000,
        healthyAfter: TimeInterval = 60,
        streams: @escaping (Int) throws -> (frames: Int, error: Error?)
    ) -> CaptureCoordinator {
        let permission = deniedPermissionManager()
        return CaptureCoordinator(
            sourceManager: SourceManager(permissionManager: permission),
            streamSource: { [unowned self] in
                streamsOpened += 1
                let plan = try streams(streamsOpened)
                return AsyncThrowingStream { continuation in
                    for _ in 0..<plan.frames { continuation.yield(self.frame) }
                    // A stream that does not fail stays open.
                    if let error = plan.error { continuation.finish(throwing: error) }
                }
            },
            recoveryDelay: delay, healthyStreamDuration: healthyAfter)
    }

    /// Issues #250, #375 and #414: a failed stream is replaced.
    func testAFailedStreamIsReplacedWithoutLeavingCapture() async throws {
        let capture = coordinator { number in
            number == 1 ? (0, self.passing) : (1, nil)
        }
        var states: [Bool] = []
        let watching = capture.$isCapturing.sink { states.append($0) }

        try await capture.startCapture()

        try await waitUntil("a frame arrives from the new stream") { capture.capturedFrame != nil }
        XCTAssertEqual(streamsOpened, 2)
        // Flickering to false would show the source list, or close the preview.
        XCTAssertEqual(states, [false, true])
        watching.cancel()
        await capture.stopCapture()
    }

    func testGivesUpOnAStreamThatKeepsFailing() async throws {
        let capture = coordinator { _ in (0, self.passing) }

        try await capture.startCapture()

        try await waitUntil("capture stops") { !capture.isCapturing }
        XCTAssertEqual(streamsOpened, 4, "the first stream and three retries")
    }

    /// Issues #250, #373 and #375: errors while replacing a stream.
    func testRetriesWhenReplacingTheStreamThrows() async throws {
        let capture = coordinator { number in
            if number == 2 { throw self.passing }
            return number == 1 ? (0, self.passing) : (1, nil)
        }

        try await capture.startCapture()

        try await waitUntil("a later attempt succeeds") { capture.capturedFrame != nil }
        XCTAssertEqual(streamsOpened, 3)
        XCTAssertTrue(capture.isCapturing)
        await capture.stopCapture()
    }

    /// A still window sends no frames. A stream of one that ran a while before
    /// failing still starts the attempts afresh, however often that happens.
    func testAStreamThatRanAWhileStartsTheRetriesAfresh() async throws {
        let error = passing
        let capture = CaptureCoordinator(
            sourceManager: SourceManager(permissionManager: deniedPermissionManager()),
            streamSource: { [unowned self] in
                streamsOpened += 1
                let fails = streamsOpened < 8
                return AsyncThrowingStream { continuation in
                    guard fails else { return }
                    Task {
                        try? await Task.sleep(nanoseconds: 60_000_000)
                        continuation.finish(throwing: error)
                    }
                }
            },
            recoveryDelay: 1_000_000, healthyStreamDuration: 0.03)

        try await capture.startCapture()

        try await waitUntil("every replacement is opened") { self.streamsOpened == 8 }
        XCTAssertTrue(capture.isCapturing)
        XCTAssertNil(capture.capturedFrame, "no frames were needed")
        await capture.stopCapture()
    }

    /// Each retry waits longer: one, two, then five times the delay.
    func testRetriesWaitLongerEachTime() async throws {
        var opened: [Date] = []
        let capture = coordinator(delay: 40_000_000) { _ in
            opened.append(Date())
            return (0, self.passing)
        }

        try await capture.startCapture()

        try await waitUntil("capture stops") { !capture.isCapturing }
        XCTAssertEqual(opened.count, 4)
        let waits = zip(opened.dropFirst(), opened).map { $0.timeIntervalSince($1) }
        for (wait, least) in zip(waits, [0.04, 0.08, 0.2]) {
            XCTAssertGreaterThanOrEqual(wait, least)
        }
    }

    /// A stream that fails soon after opening, even after sending a frame, is a
    /// failed attempt, so it is not reopened forever.
    func testAStreamThatFailsSoonCountsAsAFailedAttempt() async throws {
        let capture = coordinator { _ in (1, self.passing) }

        try await capture.startCapture()

        try await waitUntil("capture stops") { !capture.isCapturing }
        XCTAssertEqual(streamsOpened, 4, "the first stream and three retries")
    }

    /// PR #409 by @madejusz: macOS sometimes stops a stream by itself.
    func testAStreamStoppedBySystemIsReopened() async throws {
        guard #available(macOS 15.0, *) else { throw XCTSkip("Added in macOS 15") }
        let capture = coordinator { number in
            number == 1 ? (0, SCStreamError(.systemStoppedStream)) : (1, nil)
        }

        try await capture.startCapture()

        try await waitUntil("a new stream delivers") { capture.capturedFrame != nil }
        XCTAssertEqual(streamsOpened, 2)
        await capture.stopCapture()
    }

    /// Issues #250 and #375: errors that cannot be recovered from.
    func testFatalErrorsStopAtOnce() async throws {
        let capture = coordinator { _ in (0, SCStreamError(.userDeclined)) }

        try await capture.startCapture()

        try await waitUntil("capture stops") { !capture.isCapturing }
        XCTAssertEqual(streamsOpened, 1)
    }

    func testStoppingDuringRecoveryIsHonored() async throws {
        let capture = coordinator(delay: 300_000_000) { _ in (0, self.passing) }
        try await capture.startCapture()
        try await Task.sleep(nanoseconds: 50_000_000)

        await capture.stopCapture()
        try await Task.sleep(nanoseconds: 600_000_000)

        XCTAssertFalse(capture.isCapturing)
        XCTAssertEqual(streamsOpened, 1)
    }
}

/// Capture requests that overlap.
@MainActor
final class CaptureRaceTests: OverviewTestCase {
    private var streamsOpened = 0

    private func slowCoordinator() -> CaptureCoordinator {
        let permission = deniedPermissionManager()
        return CaptureCoordinator(
            sourceManager: SourceManager(permissionManager: permission),
            streamSource: { [unowned self] in
                streamsOpened += 1
                try await Task.sleep(nanoseconds: 200_000_000)
                return AsyncThrowingStream { _ in }
            })
    }

    /// A preview closed while its capture was starting must not keep capturing.
    ///
    /// Issues #155 and #249: capture continuing after its preview closed.
    func testStoppingWhileACaptureStartsCancelsIt() async throws {
        let capture = slowCoordinator()
        let starting = Task { try await capture.startCapture() }
        try await waitUntil("the stream is being opened") { self.streamsOpened == 1 }

        await capture.stopCapture()
        try await starting.value

        XCTAssertFalse(capture.isCapturing)
    }

    /// Issues #292 and #293: a second capture request.
    func testAskingTwiceOpensOneStream() async throws {
        let capture = slowCoordinator()

        async let first: Void = capture.startCapture()
        async let second: Void = capture.startCapture()
        _ = try await (first, second)

        XCTAssertEqual(streamsOpened, 1)
        XCTAssertTrue(capture.isCapturing)
        await capture.stopCapture()
    }

    func testCaptureCanStartAgainAfterBeingCancelled() async throws {
        let capture = slowCoordinator()
        let starting = Task { try await capture.startCapture() }
        try await waitUntil("the stream is being opened") { self.streamsOpened == 1 }
        await capture.stopCapture()
        try await starting.value

        try await capture.startCapture()

        XCTAssertTrue(capture.isCapturing)
        await capture.stopCapture()
    }
}

/// Frames go straight to the layer that draws them. Publishing each one as state
/// redrew the whole preview, its overlays and its window settings for every frame.
@MainActor
final class FrameDeliveryTests: OverviewTestCase {
    private func frame(width: CGFloat = 100, height: CGFloat = 50) -> CapturedFrame {
        CapturedFrame(
            contentRect: CGRect(x: 0, y: 0, width: width, height: height), contentScale: 1,
            scaleFactor: 1, surface: nil)
    }

    /// A coordinator whose stream delivers these frames and stays open.
    private func coordinator(delivering frames: [CapturedFrame]) -> CaptureCoordinator {
        CaptureCoordinator(
            sourceManager: SourceManager(permissionManager: deniedPermissionManager()),
            streamSource: {
                AsyncThrowingStream { continuation in
                    frames.forEach { continuation.yield($0) }
                }
            })
    }

    /// PR #426: frames are drawn directly.
    func testFramesOfTheSameSizeDoNotRedrawThePreview() async throws {
        let frames = Array(repeating: frame(), count: 60)
        let capture = coordinator(delivering: frames)
        var changes = 0
        var delivered = 0
        let watching = capture.objectWillChange.sink { changes += 1 }
        let counting = capture.frames.sink { _ in delivered += 1 }

        try await capture.startCapture()
        try await waitUntil("all the frames arrive") { delivered == frames.count }
        counting.cancel()

        // Starting, and the first frame's size. Not one per frame.
        XCTAssertLessThanOrEqual(changes, 3)
        watching.cancel()
        await capture.stopCapture()
    }

    func testEachFrameReachesTheViewAndAResizeIsPublished() async throws {
        let capture = coordinator(delivering: [frame(), frame(), frame(width: 200)])
        var delivered = 0
        let counting = capture.frames.sink { _ in delivered += 1 }

        try await capture.startCapture()

        try await waitUntil("all three frames arrive") { delivered == 3 }
        XCTAssertEqual(capture.frameSize, CGSize(width: 200, height: 50))
        counting.cancel()
        await capture.stopCapture()
    }

    func testStoppingClearsTheFrame() async throws {
        let capture = coordinator(delivering: [frame()])
        var last: CapturedFrame?? = .none
        let watching = capture.frames.sink { last = $0 }

        try await capture.startCapture()
        try await waitUntil("a frame arrives") { capture.frameSize != nil }
        await capture.stopCapture()

        XCTAssertNil(capture.frameSize)
        XCTAssertEqual(last.map { $0 == nil }, true, "the view is told to show nothing")
        watching.cancel()
    }

    func testTheViewShowsTheLatestSurface() throws {
        let surface = try XCTUnwrap(
            IOSurface(properties: [
                .width: 4, .height: 4, .bytesPerElement: 4, .pixelFormat: 0x4247_5241,
            ]))
        let frames = PassthroughSubject<CapturedFrame?, Never>()
        let view = CaptureView()
        view.subscribe(to: frames)

        frames.send(
            CapturedFrame(
                contentRect: CGRect(x: 0, y: 0, width: 4, height: 4), contentScale: 2,
                scaleFactor: 2, surface: surface))
        XCTAssertTrue(view.layer?.contents as AnyObject? === surface)
        XCTAssertEqual(view.layer?.contentsScale, 2)

        frames.send(nil)
        XCTAssertNil(view.layer?.contents)
    }
}

/// Issue #5.
@MainActor
final class StreamSizeTests: XCTestCase {
    private func newSize(_ configured: CGSize?, _ latest: CGSize?) -> CGSize? {
        CaptureCoordinator.newStreamSize(configured: configured, latest: latest)
    }

    func testResizedWindowsGetANewStreamSize() {
        let old = CGSize(width: 800, height: 600)
        let new = CGSize(width: 1000, height: 600)
        XCTAssertEqual(newSize(old, new), new)
    }

    func testUnchangedOrUnusableSizesAreIgnored() {
        let size = CGSize(width: 800, height: 600)
        XCTAssertNil(newSize(size, size))
        XCTAssertNil(newSize(size, CGSize(width: 801, height: 600)))
        XCTAssertNil(newSize(size, .zero))
        XCTAssertNil(newSize(size, nil))
        XCTAssertNil(newSize(nil, size))
    }

    private func streamSize(_ source: CGSize, _ preview: CGSize?) -> CGSize {
        CaptureCoordinator.streamSize(source: source, preview: preview)
    }

    /// A small preview of a large window captures only what it can show.
    ///
    /// PR #426: capture at the preview's size.
    func testTheStreamIsNoLargerThanThePreview() {
        let source = CGSize(width: 1920, height: 1080)
        XCTAssertEqual(
            streamSize(source, CGSize(width: 576, height: 324)), CGSize(width: 576, height: 324))
    }

    /// The source's shape is kept, covering a preview of another shape, so that a
    /// stretched preview looks as it did when the whole window was captured.
    func testTheSourceShapeIsKeptAndCoversThePreview() {
        let source = CGSize(width: 1000, height: 500)
        XCTAssertEqual(
            streamSize(source, CGSize(width: 200, height: 200)), CGSize(width: 400, height: 200))
    }

    /// Never more than the source in points, as before; the source size when the
    /// preview's is not known yet.
    func testNeverLargerThanTheSource() {
        let source = CGSize(width: 640, height: 320)
        XCTAssertEqual(streamSize(source, CGSize(width: 2000, height: 1000)), source)
        XCTAssertEqual(streamSize(source, nil), source)
        XCTAssertEqual(streamSize(source, .zero), source)
    }

    func testAStreamNeverRunsAtZeroFPS() {
        XCTAssertEqual(CaptureCoordinator.streamFrameRate(for: 0), 1)
        XCTAssertEqual(CaptureCoordinator.streamFrameRate(for: 30), 30)
        XCTAssertTrue(PreviewConstants.availableCaptureFrameRates.contains(0))
    }

    /// Issue #151.
    func testHiddenOrFocusedPreviewsAreSlowedOnlyWhenAsked() {
        func slowed(_ hidden: Bool, _ slowsHidden: Bool, _ focused: Bool, _ slowsFocused: Bool)
            -> Bool
        {
            CaptureCoordinator.isSlowed(
                isHidden: hidden, slowsHidden: slowsHidden, isFocused: focused,
                slowsFocused: slowsFocused)
        }
        XCTAssertFalse(slowed(false, true, false, true), "shown and not in use")
        XCTAssertFalse(slowed(true, false, true, false), "neither setting is on")
        XCTAssertTrue(slowed(true, true, false, false))
        XCTAssertTrue(slowed(false, false, true, true))
        XCTAssertFalse(slowed(true, false, false, true), "hidden, but only focus slows")
        XCTAssertFalse(slowed(false, true, true, false), "focused, but only hiding slows")
    }

    func testASlowedPreviewRunsAtOneFPSAtMost() {
        XCTAssertEqual(CaptureCoordinator.frameRate(chosen: 30, isSlowed: true), 1)
        XCTAssertEqual(CaptureCoordinator.frameRate(chosen: 30, isSlowed: false), 30)
        XCTAssertEqual(CaptureCoordinator.frameRate(chosen: 0, isSlowed: true), 0, "stays paused")
    }
}

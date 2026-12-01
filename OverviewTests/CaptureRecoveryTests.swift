import Combine
import ScreenCaptureKit
import XCTest

/// What happens when a stream fails, using stand-in streams. Related to the
/// grey and reset previews in issues #414 and #382.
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

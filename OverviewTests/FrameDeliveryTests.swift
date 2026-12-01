import Combine
import XCTest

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

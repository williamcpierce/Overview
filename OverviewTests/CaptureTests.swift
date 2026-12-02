import Defaults
import ScreenCaptureKit
import XCTest

/// Checks that were done by hand: picking a source, live video, and what happens
/// when the source changes. Uses real capture and the preview's real controls.
@MainActor
final class CaptureTests: LivePreviewTestCase {
    func testPickingASourceShowsItsLiveVideo() async throws {
        let target = openTarget("Target One")

        let (preview, coordinator) = try await startShowing("Target One")

        XCTAssertTrue(coordinator.isCapturing)
        XCTAssertEqual(coordinator.sourceWindowTitle, "Target One")
        try await waitForPicture(of: preview, "the preview is red") {
            isMostly(.red, color(in: $0, atX: 0.5, y: 0.6))
        }

        target.backgroundColor = .blue

        try await waitForPicture(of: preview, "the preview follows the change to blue") {
            isMostly(.blue, color(in: $0, atX: 0.5, y: 0.6))
        }
    }

    /// Issue #5.
    func testPreviewTakesTheShapeOfAResizedSource() async throws {
        let target = openTarget("Resizable", size: NSSize(width: 640, height: 300))
        let (preview, coordinator) = try await startShowing("Resizable")
        try await waitUntil("the preview is wide") {
            preview.frame.width > preview.frame.height * 1.5
        }

        target.setContentSize(NSSize(width: 300, height: 480))
        let shape = target.frame.width / target.frame.height

        try await waitUntil("frames take the new shape", timeout: 10) {
            guard let size = coordinator.capturedFrame?.size else { return false }
            return abs(size.width / size.height - shape) < 0.05
        }
        try await waitUntil("the preview window does too") {
            abs(preview.frame.width / preview.frame.height - shape) < 0.05
        }
    }

    /// A small preview of a large window does not capture every pixel of it: the
    /// stream is sized for what the preview can show, and follows its resizing.
    func testTheStreamIsSizedForThePreview() async throws {
        _ = openTarget("Large", size: NSSize(width: 800, height: 400))
        let (preview, coordinator) = try await startShowing(
            "Large", at: NSRect(x: 500, y: 450, width: 200, height: 100))
        let scale = preview.backingScaleFactor
        func surfaceWidth() -> Double { Double(coordinator.capturedFrame?.surface?.width ?? 0) }

        try await waitUntil("frames match the small preview", timeout: 10) {
            abs(surfaceWidth() - min(800, 200 * scale)) <= 2
        }

        preview.setContentSize(NSSize(width: 360, height: 180))

        try await waitUntil("frames grow with the preview", timeout: 10) {
            abs(surfaceWidth() - min(800, 360 * scale)) <= 2
        }
    }

    /// Issue #247: closing one source reset every preview.
    func testClosingTheSourceReturnsThePreviewToTheList() async throws {
        var target: NSWindow? = openTarget("Short Lived")
        let (preview, coordinator) = try await startShowing("Short Lived")

        destroy(&target)

        try await waitUntil("capture stops", timeout: 20) { !coordinator.isCapturing }
        XCTAssertNil(coordinator.capturedFrame)
        try await waitForPicture(of: preview, "the video is gone") {
            !isMostly(.red, color(in: $0, atX: 0.5, y: 0.6))
        }
    }

    func testClosingTheSourceCanCloseThePreview() async throws {
        Defaults[.closeOnCaptureStop] = true
        var target: NSWindow? = openTarget("Short Lived")
        _ = try await startShowing("Short Lived")

        destroy(&target)

        try await waitUntil("the preview closes", timeout: 20) {
            manager.captureCoordinators.isEmpty
        }
    }

    /// A hidden or minimized source has not gone away.
    func testHidingTheSourceKeepsTheCapture() async throws {
        let target = openTarget("Hidden")
        let (preview, coordinator) = try await startShowing("Hidden")

        target.orderOut(nil)
        try await Task.sleep(nanoseconds: 2_000_000_000)
        XCTAssertTrue(coordinator.isCapturing)

        target.backgroundColor = .blue
        target.orderFrontRegardless()
        try await waitForPicture(of: preview, "video resumes") {
            isMostly(.blue, color(in: $0, atX: 0.5, y: 0.6))
        }
    }

    /// Issues #270 and #280: the Stop Capture menu item.
    func testStopCaptureFromTheMenu() async throws {
        _ = openTarget("Stoppable")
        let (preview, coordinator) = try await startShowing("Stoppable")

        try chooseMenuItem("Stop Capture", in: preview)

        try await waitUntil("capture stops") { !coordinator.isCapturing }
        try await waitForPicture(of: preview, "the video is gone") {
            !isMostly(.red, color(in: $0, atX: 0.5, y: 0.6))
        }
    }

    /// Issues #203 and #381: frame rate changes on open previews.
    func testChangingTheFrameRateKeepsCapturing() async throws {
        _ = openTarget("Steady")
        let (_, coordinator) = try await startShowing("Steady")

        Defaults[.captureFrameRate] = 60
        try await Task.sleep(nanoseconds: 500_000_000)

        XCTAssertTrue(coordinator.isCapturing)
        XCTAssertNotNil(coordinator.capturedFrame)
    }

    /// 0 FPS closes the stream and shows no frame, but keeps the preview open, and
    /// a higher rate brings the video back.
    func testZeroFPSPausesTheCaptureAndShowsNoFrame() async throws {
        let target = openTarget("Paused")
        let (_, coordinator) = try await startShowing("Paused")

        Defaults[.captureFrameRate] = 0
        try await Task.sleep(nanoseconds: 700_000_000)
        XCTAssertTrue(coordinator.isCapturing, "the preview stays open")
        XCTAssertTrue(coordinator.isPaused)
        XCTAssertNil(coordinator.capturedFrame, "no frame is shown")

        var count = 0
        let watching = coordinator.frames.sink { _ in count += 1 }
        target.backgroundColor = .blue
        try await Task.sleep(nanoseconds: 1_000_000_000)
        XCTAssertEqual(count, 0, "no frames arrive")

        Defaults[.captureFrameRate] = 10
        try await waitUntil("frames arrive again") { count > 0 }
        watching.cancel()
        XCTAssertTrue(coordinator.isCapturing)
        XCTAssertFalse(coordinator.isPaused)
        XCTAssertNotNil(coordinator.capturedFrame)
    }

    /// At 0 FPS the preview shows no video, but still draws its title.
    func testAPausedPreviewShowsNoVideoButKeepsItsTitle() async throws {
        _ = openTarget("Titled")
        let (preview, coordinator) = try await startShowing("Titled")
        Defaults[.sourceTitleEnabled] = true
        Defaults[.captureFrameRate] = 0
        try await waitUntil("capture pauses") { coordinator.isPaused }

        /// The brightest pixel in the top left corner, where the title's text is.
        func titleBrightness(_ image: NSBitmapImageRep) -> Double {
            var brightest = 0.0
            for column in stride(from: 0.0, through: 0.15, by: 0.005) {
                for row in stride(from: 0.0, through: 0.12, by: 0.005) {
                    brightest = max(
                        brightest, color(in: image, atX: column, y: row).brightnessComponent)
                }
            }
            return brightest
        }

        try await waitForPicture(of: preview, "the video is gone") {
            share(ofPixelsNot: .red, in: $0, x: 0.3...0.7, y: 0.4...0.8) > 0.99
        }
        let withTitle = titleBrightness(try await picture(of: preview))

        Defaults[.sourceTitleEnabled] = false
        try await Task.sleep(nanoseconds: 700_000_000)
        let withoutTitle = titleBrightness(try await picture(of: preview))
        XCTAssertGreaterThan(withTitle, withoutTitle + 0.2, "the title's text is drawn")

        // The application's icon, in the bottom right corner away from the title,
        // where it is on a capture. Compared with the same corner without it.
        let beforeIcon = try await picture(of: preview)
        func iconShare(_ image: NSBitmapImageRep) -> Double {
            var different = 0
            var total = 0
            for column in stride(from: 0.88, through: 0.97, by: 0.01) {
                for row in stride(from: 0.72, through: 0.95, by: 0.01) {
                    total += 1
                    let pixel = color(in: image, atX: column, y: row)
                    let plain = color(in: beforeIcon, atX: column, y: row)
                    if abs(pixel.redComponent - plain.redComponent) > 0.008
                        || abs(pixel.greenComponent - plain.greenComponent) > 0.008
                        || abs(pixel.blueComponent - plain.blueComponent) > 0.008
                    {
                        different += 1
                    }
                }
            }
            return Double(different) / Double(total)
        }

        let again = try await picture(of: preview)
        XCTAssertLessThan(iconShare(again), 0.02, "the corner is steady without the icon")

        Defaults[.sourceIconEnabled] = true
        try await waitForPicture(of: preview, "the icon appears in its corner") {
            iconShare($0) > 0.1
        }
        let centre = try await picture(of: preview)
        XCTAssertLessThan(
            abs(
                color(in: centre, atX: 0.5, y: 0.5).brightnessComponent
                    - color(in: centre, atX: 0.5, y: 0.9).brightnessComponent), 0.05,
            "nothing in the middle")
    }

    /// Issues #249 and #261, with a live stream.
    func testReplacingPreviewsStopsTheirCapture() async throws {
        _ = openTarget("Replaced")
        let (_, coordinator) = try await startShowing("Replaced")

        Defaults[.closeWindowsOnApply] = true
        manager.applyLayout(Layout(name: "empty", windows: []))

        try await waitUntil("capture stops") { !coordinator.isCapturing }
    }

    /// Issue #261, after a real capture.
    func testAPreviewThatCapturedIsFreedWhenClosed() async throws {
        _ = openTarget("Freed")
        weak var coordinator: CaptureCoordinator?
        weak var preview: NSWindow?
        do {
            let (window, capture) = try await startShowing("Freed")
            preview = window
            coordinator = capture
            try chooseMenuItem("Close Window", in: window)
        }

        try await waitUntil("the capture is released") { coordinator == nil }
        _ = preview
    }

    /// A game can replace its window, for example when it switches to full screen.
    /// Recovery then follows the new window. PR #409 by @madejusz.
    func testRecoveryFollowsAWindowThatWasReplaced() async throws {
        var original: NSWindow? = openTarget("Replaced")
        let (_, coordinator) = try await startShowing("Replaced")
        let replacement = openTarget("Replaced", color: .blue)
        let newID = CGWindowID(replacement.windowNumber)
        destroy(&original)

        // macOS goes on listing a closed window for a moment.
        for _ in 0..<50 where coordinator.selectedSource?.windowID != newID {
            await coordinator.reacquireSource()
            try await Task.sleep(nanoseconds: 100_000_000)
        }

        XCTAssertEqual(coordinator.selectedSource?.windowID, newID)
        XCTAssertEqual(coordinator.sourceWindowTitle, "Replaced")
    }
}

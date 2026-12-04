import Combine
import Defaults
import ScreenCaptureKit
import SwiftUI
import XCTest

/// Checks that were done by hand on the source list and on previews showing live
/// video, using the preview's real window and menu.
@MainActor
final class SourceListTests: LivePreviewTestCase {
    /// Issue #404.
    func testTheListFollowsWindowsOpeningAndClosing() async throws {
        let firstVersion = previews.sourceListVersion
        _ = try openPreview()
        try await waitUntil("the preview lists its sources") {
            previews.sourceListVersion != firstVersion
        }

        let name = "Opened Later \(UUID().uuidString)"
        var later: NSWindow? = openTarget(name)
        try await waitUntil("the new window is listed") { offeredTitles.contains(name) }

        destroy(&later)
        try await waitUntil("the closed window is removed") { !offeredTitles.contains(name) }
    }

    /// Issue #184.
    func testTheTitleFilterAppliesToTheList() async throws {
        _ = openTarget("Public Notes")
        _ = openTarget("Secret Notes")
        _ = try openPreview()
        try await waitUntil("both are listed") {
            Set(offeredTitles).isSuperset(of: ["Public Notes", "Secret Notes"])
        }

        Defaults[.titleFilterTerms] = ["secret"]
        await previews.updateAvailableSources()

        XCTAssertTrue(offeredTitles.contains("Public Notes"))
        XCTAssertFalse(offeredTitles.contains("Secret Notes"))
    }

    func testAnUnchangedListIsLeftAlone() async throws {
        _ = openTarget("Constant")
        _ = try openPreview()
        try await waitUntil("it is listed") { offeredTitles.contains("Constant") }
        // Let the refresh made when the preview appeared finish.
        try await Task.sleep(nanoseconds: 1_000_000_000)

        // Windows can still be going away, so compare only across a quiet refresh.
        for _ in 0..<20 {
            let version = previews.sourceListVersion
            let windows = Set(previews.availableSources.map(\.windowID))

            await previews.updateAvailableSources(onlyIfChanged: true)

            if Set(previews.availableSources.map(\.windowID)) == windows {
                XCTAssertEqual(previews.sourceListVersion, version)
                return
            }
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        XCTFail("The window list never settled")
    }
}

@MainActor
final class PreviewBehaviorTests: LivePreviewTestCase {
    private let wholeVideo = 0.6

    private func showsRed(_ image: NSBitmapImageRep) -> Bool {
        isMostly(.red, color(in: image, atX: 0.5, y: wholeVideo))
    }

    /// Issue #245.
    func testADuplicateShowsTheSameVideo() async throws {
        _ = openTarget("Original")
        let (preview, _) = try await startShowing("Original")
        let before = Set(NSApp.windows)

        try chooseMenuItem("Duplicate Window", in: preview)

        try await waitUntil("both previews capture") {
            manager.captureCoordinators.count == 2
                && manager.captureCoordinators.allSatisfy { $0.capturedFrame != nil }
        }
        let copy = try XCTUnwrap(
            NSApp.windows.first {
                !before.contains($0)
                    && $0.contentView?.ancestorOrSelf(ofType: NSHostingView<PreviewView>.self)
                        != nil
            })
        try await waitForPicture(of: copy, "the copy is red") { showsRed($0) }
        try await waitForPicture(of: preview, "the original is still red") { showsRed($0) }
    }

    func testClickingAPreviewAsksToFocusItsSource() async throws {
        _ = openTarget("Clicked")
        let (preview, _) = try await startShowing("Clicked")
        try await Task.sleep(nanoseconds: 300_000_000)

        try click(preview)

        XCTAssertEqual(focusRequests, ["Clicked"])
    }

    func testHidingAllPreviews() async throws {
        _ = openTarget("Hideable")
        let (preview, _) = try await startShowing("Hideable")
        try await waitForPicture(of: preview, "shown") { showsRed($0) }

        previews.hideAllPreviews = true
        try await waitForPicture(of: preview, "hidden") { !showsRed($0) }

        previews.hideAllPreviews = false
        try await waitForPicture(of: preview, "shown again") { showsRed($0) }
    }

    func testHidingPreviewsOfInactiveApplications() async throws {
        _ = openTarget("Background")
        let (preview, _) = try await startShowing("Background")
        // Makes the app look at which application is really frontmost: not this one.
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: nil)
        try await waitUntil("focus is known to be elsewhere") { !sources.isOverviewActive }

        Defaults[.hideInactiveApplications] = true
        try await waitForPicture(of: preview, "hidden") { !showsRed($0) }

        previews.editModeEnabled = true
        try await waitForPicture(of: preview, "shown while editing") { showsRed($0) }

        previews.editModeEnabled = false
        Defaults[.hideInactiveApplications] = false
        try await waitForPicture(of: preview, "shown") { showsRed($0) }
    }

    /// Issue #246, and the top and bottom title positions.
    func testTheTitleAppearsWhereItIsPlaced() async throws {
        _ = openTarget("A Title")
        let (preview, _) = try await startShowing("A Title")
        let thirds = [0.03...0.30, 0.37...0.63, 0.70...0.97]
        let upper = 0.05...0.22
        let lower = 0.78...0.95

        func titleIsIn(_ third: Int, _ band: ClosedRange<Double>, _ image: NSBitmapImageRep)
            -> Bool
        {
            let covered = thirds.map { share(ofPixelsNot: .red, in: image, x: $0, y: band) }
            return covered[third] > 0.05
                && covered.indices.allSatisfy { $0 == third || covered[$0] < covered[third] / 2 }
        }

        for (alignment, third) in [(TitleAlignment.left, 0), (.center, 1), (.right, 2)] {
            Defaults[.sourceTitleAlignment] = alignment
            try await waitForPicture(of: preview, "title \(alignment) at the top") {
                titleIsIn(third, upper, $0)
            }
        }

        Defaults[.sourceTitleAtTop] = false
        try await waitForPicture(of: preview, "title at the bottom") {
            titleIsIn(2, lower, $0)
        }
    }

    /// Issue #207: the real window's limit follows the source's shape.
    func testTheMinimumSizeFollowsTheLockedShape() async throws {
        _ = openTarget("Very Wide", size: NSSize(width: 900, height: 225))
        let (preview, coordinator) = try await startShowing("Very Wide")

        try await waitUntil("the limit is four to one") {
            abs(preview.contentMinSize.width - 200) < 2
                && abs(preview.contentMinSize.height - 50) < 2
        }

        await coordinator.stopCapture()
        try await waitUntil("the limit returns to normal") {
            abs(preview.contentMinSize.width - 100) < 2
        }
    }

    /// Issue #218.
    func testTheApplicationIconIsShownOnRequest() async throws {
        _ = openTarget("Iconic")
        let (preview, _) = try await startShowing("Iconic")
        // The bottom right corner, away from the title.
        func covered(_ image: NSBitmapImageRep) -> Double {
            share(ofPixelsNot: .red, in: image, x: 0.88...0.97, y: 0.72...0.95)
        }
        try await waitForPicture(of: preview, "no icon by default") { covered($0) < 0.05 }

        Defaults[.sourceIconEnabled] = true
        try await waitForPicture(of: preview, "the icon appears") { covered($0) > 0.2 }
    }

    /// Issue #25. The test process plays no sound, so levels are sent as a stream
    /// would send them.
    func testTheAudioMeterShowsTheSourcesSound() async throws {
        Defaults[.audioMeterColor] = .blue
        _ = openTarget("Loud")
        let (preview, coordinator) = try await startShowing("Loud")
        try XCTSkipIf(
            coordinator.isSourceWindowFocused,
            "The test process is in front, so the meter rightly keeps none of its sound")
        /// Pixels in the left corner on the given side, away from the title, that are
        /// the live bars' blue, or with `faint`, at least bluer than red.
        func meterPixels(_ image: NSBitmapImageRep, atTop: Bool, faint: Bool = false) -> Int {
            let width = image.pixelsWide
            let height = image.pixelsHigh
            let rows = atTop ? 0..<(height / 4) : (height * 3 / 4)..<height
            return rows.reduce(0) { count, row in
                count
                    + (0..<(width / 6)).filter { column in
                        let color =
                            image.colorAt(x: column, y: row)?.usingColorSpace(.sRGB) ?? .clear
                        return faint
                            ? color.blueComponent > color.redComponent + 0.1
                            : isMostly(.blue, color)
                    }.count
            }
        }
        var sending = true
        let sound = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
            Task { @MainActor in
                if sending { coordinator.audioLevels.send([1, 1, 1, 1]) }
            }
        }
        defer { sound.invalidate() }

        try await Task.sleep(nanoseconds: 500_000_000)
        try await waitForPicture(of: preview, "no meter while it is off") {
            meterPixels($0, atTop: false) == 0
        }

        Defaults[.audioMeterEnabled] = true
        try await waitForPicture(of: preview, "the bars rise") {
            meterPixels($0, atTop: false) > 20
        }

        Defaults[.sourceTitleAtTop] = false
        try await waitForPicture(of: preview, "the bars move away from the title") {
            meterPixels($0, atTop: true) > 20 && meterPixels($0, atTop: false) == 0
        }

        sending = false
        try await waitForPicture(of: preview, "the live bars fall in silence") {
            meterPixels($0, atTop: true) == 0
        }
        // Well after the live bars have gone, the faint peaks still say who it was.
        try await Task.sleep(nanoseconds: 1_500_000_000)
        try await waitForPicture(of: preview, "the peaks stay after the sound") {
            meterPixels($0, atTop: true) == 0 && meterPixels($0, atTop: true, faint: true) > 20
        }
    }

    /// Keeps a source changing, so that its stream has frames to deliver.
    private func animate(_ target: NSWindow) -> Timer {
        var blue = false
        return Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
            Task { @MainActor in
                blue.toggle()
                target.backgroundColor = blue ? .blue : .red
            }
        }
    }

    /// Frames delivered in a second and a half, once the stream has settled.
    private func framesInASecondAndAHalf(
        of coordinator: CaptureCoordinator, frameRate: Double
    ) async throws -> Int {
        try await waitUntil("the stream runs at \(frameRate) a second") {
            coordinator.frameRate == frameRate
        }
        try await Task.sleep(nanoseconds: 500_000_000)
        var count = 0
        let watching = coordinator.frames.sink { _ in count += 1 }
        try await Task.sleep(nanoseconds: 1_500_000_000)
        watching.cancel()
        return count
    }

    /// Issue #151, measured on the real stream.
    func testHiddenPreviewsCanRunAtALowerFrameRate() async throws {
        let target = openTarget("Busy")
        let (_, coordinator) = try await startShowing("Busy")
        let animation = animate(target)
        defer { animation.invalidate() }
        func framesInASecondAndAHalf(frameRate: Double) async throws -> Int {
            try await self.framesInASecondAndAHalf(of: coordinator, frameRate: frameRate)
        }

        previews.hideAllPreviews = true
        let unchanged = try await framesInASecondAndAHalf(frameRate: Defaults[.captureFrameRate])
        XCTAssertGreaterThan(unchanged, 7, "off by default")

        Defaults[.slowHiddenPreviews] = true
        let slowed = try await framesInASecondAndAHalf(frameRate: 1)
        XCTAssertLessThanOrEqual(slowed, 3, "about one a second while hidden")

        previews.hideAllPreviews = false
        let restored = try await framesInASecondAndAHalf(frameRate: Defaults[.captureFrameRate])
        XCTAssertGreaterThan(restored, 7, "full rate again once shown")
    }

    /// Issue #151: the window in use is in front of the user, so its preview can
    /// run slowly. The target belongs to the test process, which is brought forward.
    func testTheFocusedWindowsPreviewCanRunAtALowerFrameRate() async throws {
        let target = openTarget("In Use")
        let (_, coordinator) = try await startShowing("In Use")
        let animation = animate(target)
        defer { animation.invalidate() }

        NSApp.activate(ignoringOtherApps: true)
        target.makeKeyAndOrderFront(nil)
        let deadline = Date().addingTimeInterval(5)
        while !coordinator.isSourceWindowFocused, Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        try XCTSkipUnless(
            coordinator.isSourceWindowFocused, "The test process could not be brought forward")

        let unchanged = try await framesInASecondAndAHalf(
            of: coordinator, frameRate: Defaults[.captureFrameRate])
        XCTAssertGreaterThan(unchanged, 7, "off by default")

        Defaults[.slowFocusedPreviews] = true
        let slowed = try await framesInASecondAndAHalf(of: coordinator, frameRate: 1)
        XCTAssertLessThanOrEqual(slowed, 3, "about one a second while in use")

        Defaults[.slowFocusedPreviews] = false
        let restored = try await framesInASecondAndAHalf(
            of: coordinator, frameRate: Defaults[.captureFrameRate])
        XCTAssertGreaterThan(restored, 7, "full rate again once the setting is off")
    }

    /// Issue #253, as drawn on this version of macOS.
    func testTheEditIndicatorAppearsInTheCorner() async throws {
        _ = openTarget("Marked")
        let (preview, _) = try await startShowing("Marked")
        Defaults[.focusBorderColor] = .black
        func corner(_ image: NSBitmapImageRep) -> Double {
            share(ofPixelsNot: .red, in: image, x: 0.975...0.995, y: 0.95...0.99)
        }
        try await waitForPicture(of: preview, "no mark when not editing") { corner($0) < 0.1 }

        previews.editModeEnabled = true

        try await waitForPicture(of: preview, "the mark appears") { corner($0) > 0.3 }
    }

    /// Issue #192.
    func testKeepOnTopChangesTheRealWindow() async throws {
        _ = openTarget("Level")
        let (preview, _) = try await startShowing("Level")
        try await waitUntil("on top") { preview.level == .statusBar + 1 }

        Defaults[.keepPreviewsOnTop] = false
        try await waitUntil("an ordinary window") { preview.level == .normal }

        Defaults[.keepPreviewsOnTop] = true
        try await waitUntil("on top again") { preview.level == .statusBar + 1 }
    }

    /// Opacity fades the whole window, so overlays hide the picture beneath them as
    /// they do when opaque, and it holds at 0 FPS, where there is no video.
    func testOpacityFadesTheWholeWindowAtAnyFrameRate() async throws {
        _ = openTarget("Opacity")
        let (preview, coordinator) = try await startShowing("Opacity")
        func isAt(_ opacity: CGFloat) -> Bool { abs(preview.alphaValue - opacity) < 0.001 }
        try await waitUntil("the default opacity") { isAt(0.95) }

        Defaults[.windowOpacity] = 0.5
        try await waitUntil("half opacity", timeout: 2) { isAt(0.5) }

        Defaults[.captureFrameRate] = 0
        try await waitUntil("paused") { coordinator.isPaused }
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertTrue(isAt(0.5), "still half at 0 FPS")

        Defaults[.windowOpacity] = 0.8
        try await waitUntil("changed at 0 FPS", timeout: 2) { isAt(0.8) }
    }

    /// Each window setting reaches open previews when it changes, not at the next
    /// change of something else. Previews no longer redraw for every frame, which
    /// used to hide that these were not watched.
    ///
    /// Issues #203 and #209: settings reaching open previews.
    func testWindowSettingsApplyToOpenPreviewsStraightAway() async throws {
        _ = openTarget("Settings")
        let (preview, _) = try await startShowing("Settings")
        try await waitUntil("a shadow by default") { preview.hasShadow }
        // A new preview redraws while it takes its source's shape, which would apply
        // any setting. Wait until it is still.
        try await Task.sleep(nanoseconds: 1_500_000_000)

        Defaults[.windowShadowEnabled] = false
        try await waitUntil("the shadow goes", timeout: 2) { !preview.hasShadow }

        Defaults[.assignPreviewsToAllDesktops] = true
        try await waitUntil("on all desktops, full screen ones too", timeout: 2) {
            preview.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .fullScreenAuxiliary])
        }

        Defaults[.managedByMissionControl] = false
        try await waitUntil("hidden in Mission Control", timeout: 2) {
            preview.collectionBehavior.contains(.transient)
                && !preview.collectionBehavior.contains(.managed)
        }

        Defaults[.managedByMissionControl] = true
        try await waitUntil("shown in Mission Control again", timeout: 2) {
            preview.collectionBehavior.contains(.managed)
                && !preview.collectionBehavior.contains(.transient)
        }
    }

    /// Issues #360 and #221.
    func testTheAspectSettingActsOnACapturingPreview() async throws {
        _ = openTarget("Wide", size: NSSize(width: 640, height: 320))
        let (preview, coordinator) = try await startShowing("Wide")
        try await waitUntil("locked") { preview.contentAspectRatio.width > 0 }

        Defaults[.syncAspectRatio] = false
        try await waitUntil("unlocked by the setting") { preview.contentAspectRatio == .zero }

        Defaults[.syncAspectRatio] = true
        try await waitUntil("locked again") { preview.contentAspectRatio.width > 0 }

        await coordinator.stopCapture()
        try await waitUntil("unlocked by stopping") { preview.contentAspectRatio == .zero }
    }

    /// Issue #194.
    func testKeepingTheHeight() async throws {
        Defaults[.aspectAdjustsWidth] = true
        _ = openTarget("Tall", size: NSSize(width: 300, height: 450))
        let (preview, _) = try await startShowing("Tall")

        try await waitUntil("narrowed to fit") {
            abs(preview.frame.width / preview.frame.height - 300.0 / 450.0) < 0.03
        }
        XCTAssertEqual(preview.frame.height, 200, accuracy: 1)
    }

    func testEditModeFromTheMenu() async throws {
        _ = openTarget("Editable")
        let (preview, _) = try await startShowing("Editable")

        try chooseMenuItem("Edit Mode", in: preview)
        try await waitUntil("resizable") { preview.styleMask.contains(.resizable) }

        try chooseMenuItem("Edit Mode", in: preview)
        try await waitUntil("fixed") { !preview.styleMask.contains(.resizable) }
    }

    /// Issues #372 and #422, from real previews.
    func testCyclingFocusesAPreviewedSource() async throws {
        _ = openTarget("Cycled")
        _ = try await startShowing("Cycled")
        let shortcuts = ShortcutManager(sourceManager: sources, previewManager: previews)
        shortcuts.cycleTargets = { [manager] in manager!.cycleTargets() }

        shortcuts.cyclePreviews(forward: true)

        XCTAssertEqual(focusRequests, ["Cycled"])
    }
}

/// PR #424, with real previews: layouts and restarts reopen their windows.
@MainActor
final class SavedSourcePreviewTests: LivePreviewTestCase {
    private func closeAll() async throws {
        Defaults[.closeWindowsOnApply] = true
        manager.applyLayout(Layout(name: "empty", windows: []))
        try await waitUntil("previews close") { manager.captureCoordinators.isEmpty }
    }

    private func waitForCapture(of title: String) async throws {
        try await waitUntil("\(title) is captured again", timeout: 10) {
            manager.captureCoordinators.first?.capturedFrame != nil
                && manager.captureCoordinators.first?.sourceWindowTitle == title
        }
    }

    func testApplyingALayoutReopensItsWindows() async throws {
        _ = openTarget("Remembered")
        _ = try await startShowing("Remembered")
        let layout = try XCTUnwrap(layouts.createLayout(name: "Saved"))
        XCTAssertEqual(layout.windows.first?.source?.title, "Remembered")
        try await closeAll()

        manager.applyLayout(layout)

        try await waitForCapture(of: "Remembered")
    }

    func testRestoringAfterRestartReopensTheWindow() async throws {
        Defaults[.createOnLaunch] = false
        manager.handleWindowsOnLaunch()
        _ = openTarget("Persistent")
        _ = try await startShowing("Persistent")
        manager.handleWindowsOnQuit()
        try await closeAll()

        manager.handleWindowsOnLaunch()

        try await waitForCapture(of: "Persistent")
    }

    func testAWindowThatOpensShortlyAfterIsStillFound() async throws {
        var first: NSWindow? = openTarget("Late Arrival")
        _ = try await startShowing("Late Arrival")
        let layout = try XCTUnwrap(layouts.createLayout(name: "Late"))
        try await closeAll()
        destroy(&first)
        // macOS goes on reporting a closed window for a moment.
        try await Task.sleep(nanoseconds: 1_000_000_000)

        manager.applyLayout(layout)
        try await Task.sleep(nanoseconds: 800_000_000)
        _ = openTarget("Late Arrival")

        try await waitForCapture(of: "Late Arrival")
    }

    /// A minimized or hidden window is still reopened, once nothing better turns up.
    func testAHiddenWindowIsStillFound() async throws {
        let target = openTarget("Tucked Away")
        _ = try await startShowing("Tucked Away")
        let layout = try XCTUnwrap(layouts.createLayout(name: "Hidden"))
        try await closeAll()
        target.orderOut(nil)

        manager.applyLayout(layout)

        try await waitUntil("it is chosen", timeout: 10) {
            manager.captureCoordinators.first?.isCapturing == true
        }
        XCTAssertEqual(manager.captureCoordinators.first?.sourceWindowTitle, "Tucked Away")
    }

    func testTurningTheSettingOffSavesOnlyPositions() async throws {
        Defaults[.rememberPreviewSources] = false
        _ = openTarget("Forgotten")
        _ = try await startShowing("Forgotten")

        let layout = try XCTUnwrap(layouts.createLayout(name: "Positions"))

        XCTAssertNil(layout.windows.first?.source)
    }
}

import AppKit
import XCTest

final class ScreenGeometryTests: XCTestCase {
    private let screens = [NSRect(x: 0, y: 0, width: 1000, height: 800)]

    func testReachability() {
        XCTAssertTrue(NSRect(x: 100, y: 100, width: 300, height: 200).isReachable(in: screens))
        XCTAssertTrue(NSRect(x: 940, y: 100, width: 300, height: 200).isReachable(in: screens))
        XCTAssertFalse(NSRect(x: 990, y: 100, width: 300, height: 200).isReachable(in: screens))
        XCTAssertFalse(NSRect(x: 2000, y: 100, width: 300, height: 200).isReachable(in: screens))
        XCTAssertFalse(NSRect(x: 100, y: 100, width: 300, height: 200).isReachable(in: []))
    }

    /// Issues #144 and #145: off-screen and shifted previews.
    func testFarOffScreenFramesAreBroughtBack() throws {
        let screen = try XCTUnwrap(NSScreen.main)
        let lost = NSRect(x: 100_000, y: 100_000, width: 300, height: 200)
        XCTAssertTrue(screen.visibleFrame.intersects(lost.ensureOnScreen()))
    }

    func testSizesAreKeptWithinLimits() {
        let tiny = NSRect(x: 100, y: 100, width: 1, height: 1).ensureOnScreen()
        XCTAssertEqual(tiny.size, NSSize(width: 100, height: 50))
    }
}

/// Issue #235.
@MainActor
final class ColorPanelPlacementTests: XCTestCase {
    private let screen = NSRect(x: 0, y: 0, width: 1000, height: 800)
    private let panel = NSSize(width: 200, height: 300)

    private func origin(beside window: NSRect) -> NSPoint {
        ColorPanelPlacement.origin(panelSize: panel, beside: window, within: screen)
    }

    func testOpensToTheRightWithTopsLevel() {
        XCTAssertEqual(
            origin(beside: NSRect(x: 100, y: 100, width: 400, height: 500)),
            NSPoint(x: 508, y: 300))
    }

    func testMovesLeftWhenThereIsNoRoomAndStaysOnScreen() {
        XCTAssertEqual(origin(beside: NSRect(x: 500, y: 100, width: 400, height: 500)).x, 292)
        XCTAssertEqual(origin(beside: NSRect(x: 0, y: -50, width: 1000, height: 200)).y, 0)
    }

    func testSitsAboveTheWindowItBelongsTo() {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
        window.level = .statusBar + 2
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled],
            backing: .buffered, defer: true)

        ColorPanelPlacement.place(panel, beside: window)

        XCTAssertGreaterThan(panel.level.rawValue, window.level.rawValue)
    }
}

@MainActor
final class WindowServiceTests: OverviewTestCase {
    private func makeWindow() throws -> NSWindow {
        try WindowServices.shared.windowConfiguration.createWindow(
            with: NSRect(x: 100, y: 100, width: 300, height: 100))
    }

    func testAspectRatioIsAppliedWhileCapturing() throws {
        let window = try makeWindow()
        WindowServices.shared.windowAspect.synchronizeAspectRatio(
            for: window, aspectRatio: 2, isCapturing: true, isEnabled: true)
        XCTAssertEqual(window.frame.height, 150, accuracy: 1)
        XCTAssertEqual(window.contentAspectRatio.width, 2)
    }

    /// Issues #221 and #360.
    func testAspectLockIsReleasedWhenCaptureStopsOrSyncIsOff() throws {
        let aspect = WindowServices.shared.windowAspect
        for (isCapturing, isEnabled) in [(false, true), (true, false)] {
            let window = try makeWindow()
            aspect.synchronizeAspectRatio(
                for: window, aspectRatio: 2, isCapturing: true, isEnabled: true)

            aspect.synchronizeAspectRatio(
                for: window, aspectRatio: 2, isCapturing: isCapturing, isEnabled: isEnabled)
            XCTAssertEqual(window.contentAspectRatio, .zero)
        }
    }

    func testAspectLockIsAppliedEvenWhenTheSizeAlreadyMatches() throws {
        let window = try makeWindow()
        WindowServices.shared.windowAspect.synchronizeAspectRatio(
            for: window, aspectRatio: 3, isCapturing: true, isEnabled: true)
        XCTAssertEqual(window.contentAspectRatio.width, 3)
    }

    /// Issue #194.
    func testAspectCanKeepTheHeightAndChangeTheWidth() throws {
        let window = try makeWindow()
        WindowServices.shared.windowAspect.synchronizeAspectRatio(
            for: window, aspectRatio: 2, isCapturing: true, isEnabled: true, adjustsWidth: true)
        XCTAssertEqual(window.frame.size.width, 200, accuracy: 1)
        XCTAssertEqual(window.frame.size.height, 100, accuracy: 1)
    }

    func testEditModeControlsResizingAndMoving() throws {
        let window = try makeWindow()
        let configuration = WindowServices.shared.windowConfiguration

        configuration.updateResizability(window, isEditable: true)
        XCTAssertTrue(window.styleMask.contains(.resizable))
        configuration.updateResizability(window, isEditable: false)
        XCTAssertFalse(window.styleMask.contains(.resizable))

        configuration.updateMovability(window, isMovable: false)
        XCTAssertFalse(window.isMovable)
    }

    /// Issue #192.
    func testPreviewLevel() {
        let service = WindowServices.shared.windowConfiguration
        XCTAssertEqual(service.previewLevel(keepOnTop: true), .statusBar + 1)
        XCTAssertEqual(service.previewLevel(keepOnTop: false), .normal)
    }

    /// Issue #212: Mission Control.
    func testMissionControlSetting() throws {
        let window = try makeWindow()
        let configuration = WindowServices.shared.windowConfiguration
        configuration.updateMissionControl(window, isManaged: true)
        XCTAssertTrue(window.collectionBehavior.contains(.managed))
        configuration.updateMissionControl(window, isManaged: false)
        XCTAssertFalse(window.collectionBehavior.contains(.managed))
        XCTAssertTrue(window.collectionBehavior.contains(.transient))
    }

    /// "Show on all desktops" changes only its own behavior.
    ///
    /// Issues #217 and #237: all desktops. A full screen application's desktop
    /// counts too: without `.fullScreenAuxiliary` no preview shows there, its own
    /// application's included.
    func testAllDesktopsSetting() throws {
        let window = try makeWindow()
        let configuration = WindowServices.shared.windowConfiguration
        configuration.updateMissionControl(window, isManaged: false)

        configuration.updateAllDesktops(window, joinsAll: true)
        XCTAssertTrue(window.collectionBehavior.contains(.canJoinAllSpaces))
        XCTAssertTrue(window.collectionBehavior.contains(.fullScreenAuxiliary))
        XCTAssertTrue(window.collectionBehavior.contains(.transient))

        configuration.updateAllDesktops(window, joinsAll: false)
        XCTAssertFalse(window.collectionBehavior.contains(.canJoinAllSpaces))
        XCTAssertFalse(window.collectionBehavior.contains(.fullScreenAuxiliary))
        XCTAssertTrue(window.collectionBehavior.contains(.transient))
    }

    /// Issue #415: a window that cannot become key draws inactive buttons.
    func testSetupWindowCanBecomeKey() {
        let window = OnboardingWindow(
            contentRect: .zero, styleMask: [.fullSizeContentView], backing: .buffered, defer: true)
        XCTAssertTrue(window.canBecomeKey)
    }
}

/// Issue #198 and PR #424: previews may cover the menu bar and Dock.
final class MenuBarPlacementTests: XCTestCase {
    private let screens = [
        NSRect(x: 0, y: 0, width: 1000, height: 800),
        NSRect(x: 1000, y: 0, width: 1000, height: 800),
    ]

    private func constrained(_ frame: NSRect) -> NSRect {
        PreviewWindow(
            contentRect: .zero, styleMask: [.fullSizeContentView], backing: .buffered, defer: true
        ).constrain(frame, to: screens)
    }

    func testTheTopOfTheScreenIsAllowed() {
        let atTop = NSRect(x: 100, y: 700, width: 300, height: 100)
        XCTAssertEqual(constrained(atTop), atTop)
    }

    func testSpanningTwoDisplaysIsAllowed() {
        let across = NSRect(x: 900, y: 100, width: 300, height: 100)
        XCTAssertEqual(constrained(across), across)
    }

    func testFramesPastTheDesktopAreBroughtIn() {
        XCTAssertEqual(
            constrained(NSRect(x: -50, y: 900, width: 300, height: 100)),
            NSRect(x: 0, y: 700, width: 300, height: 100))
        // Larger than the desktop: enough stays on screen to take hold of.
        XCTAssertEqual(constrained(NSRect(x: 5000, y: 0, width: 3000, height: 100)).minX, 1950)
    }

    /// Issue #144: placement near the menu bar.
    @MainActor func testRestoredFramesKeepTheirPlaceOverTheMenuBar() throws {
        let screen = try XCTUnwrap(NSScreen.screens.first).frame
        let atTop = NSRect(x: screen.minX + 50, y: screen.maxY - 100, width: 300, height: 100)
        XCTAssertEqual(atTop.ensureOnScreen(), atTop)
    }
}

/// "Show in Mission Control" sets one behavior or the other, never both.
final class MissionControlBehaviorTests: XCTestCase {
    private func behavior(_ start: NSWindow.CollectionBehavior, _ shown: Bool)
        -> NSWindow.CollectionBehavior
    {
        WindowConfigurationService.behavior(start, showsInMissionControl: shown)
    }

    func testOnAndOffAreBothExplicit() {
        XCTAssertEqual(behavior([], true), [.managed])
        XCTAssertEqual(behavior([], false), [.transient])
    }

    func testSwitchingKeepsOtherBehaviors() {
        let onAllDesktops: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .managed]
        XCTAssertEqual(behavior(onAllDesktops, false), [.canJoinAllSpaces, .transient])
        XCTAssertEqual(behavior([.canJoinAllSpaces, .transient], true), onAllDesktops)
        XCTAssertEqual(behavior([.stationary], true), [.managed])
    }
}

/// Where a new preview opens.
@MainActor
final class NewPreviewPlacementTests: OverviewTestCase {
    private let position = WindowServices.shared.windowPosition

    private func frame(_ width: CGFloat, _ height: CGFloat, count: Int) -> NSRect {
        position.createDefaultFrame(defaultWidth: width, defaultHeight: height, windowCount: count)
    }

    func testTheFirstOpensCenteredAndEachNextOneOffset() throws {
        let screen = try XCTUnwrap(NSScreen.main).visibleFrame
        let first = frame(288, 162, count: 0)
        let second = frame(288, 162, count: 1)

        XCTAssertEqual(first.size, CGSize(width: 288, height: 162))
        XCTAssertEqual(first.midX, screen.midX, accuracy: 1)
        XCTAssertEqual(first.midY, screen.midY, accuracy: 1)
        XCTAssertEqual(second.minX - first.minX, 25)
        XCTAssertEqual(second.minY - first.minY, -25)
    }

    func testNoSmallerThanAPreviewCanBe() {
        XCTAssertEqual(frame(10, 10, count: 0).size, PreviewWindow.minimumSize)
    }
}

/// Dragging a preview in edit mode moves the window itself, by the pointer's
/// travel, because `performDrag` did nothing for a preview showing its source
/// list.
final class WindowDragTests: XCTestCase {
    func testWindowFollowsThePointer() {
        let drag = WindowDrag(pointer: NSPoint(x: 500, y: 400), origin: NSPoint(x: 100, y: 200))

        XCTAssertEqual(drag.origin(movedTo: NSPoint(x: 500, y: 400)), NSPoint(x: 100, y: 200))
        XCTAssertEqual(drag.origin(movedTo: NSPoint(x: 560, y: 350)), NSPoint(x: 160, y: 150))
        XCTAssertEqual(drag.origin(movedTo: NSPoint(x: 300, y: 450)), NSPoint(x: -100, y: 250))
    }
}

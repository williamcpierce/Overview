import Defaults
import SwiftUI
import XCTest

@MainActor
final class WindowManagerTests: OverviewTestCase {
    private var manager: WindowManager!
    private var layouts: LayoutManager!
    private var storage: WindowStorageService { WindowServices.shared.windowStorage }
    private let frames = [
        NSRect(x: 100, y: 400, width: 300, height: 200),
        NSRect(x: 450, y: 400, width: 300, height: 200),
    ]

    override func setUp() async throws {
        try await super.setUp()
        let permission = deniedPermissionManager()
        let sources = SourceManager(permissionManager: permission)
        let previews = PreviewManager(sourceManager: sources, permissionManager: permission)
        layouts = LayoutManager()
        manager = WindowManager(
            previewManager: previews, sourceManager: sources,
            permissionManager: permission, layoutManager: layouts)
    }

    override func tearDown() async throws {
        Defaults[.closeWindowsOnApply] = true
        manager.applyLayout(Layout(name: "empty", windows: []))
        try await waitUntil("all previews close") { storage.collectWindows().isEmpty }
        try await super.tearDown()
    }

    private var openFrames: [NSRect] {
        storage.collectWindows().map(\.frame).sorted { $0.minX < $1.minX }
    }

    private func open(_ frames: [NSRect]) throws {
        for frame in frames { try manager.createWindow(at: frame) }
    }

    private func previewWindows() -> [NSWindow] {
        NSApp.windows.filter {
            $0.contentView?.ancestorOrSelf(ofType: NSHostingView<PreviewView>.self) != nil
        }
    }

    func testCreatesPreviewsAtTheRequestedFrames() throws {
        try open(frames)
        XCTAssertEqual(openFrames, frames)
        XCTAssertEqual(manager.captureCoordinators.count, 2)
    }

    /// A closed preview must not be saved into layouts or keep its capture.
    ///
    /// Issues #234, #254 and #257 (PR #427): closing previews.
    func testClosingAPreviewReleasesIt() async throws {
        try open(frames)
        let window = try XCTUnwrap(previewWindows().first)

        manager.closeWindow(window)

        try await waitUntil("the preview is released") { window.contentView == nil }
        XCTAssertEqual(manager.captureCoordinators.count, 1)
        XCTAssertEqual(storage.collectWindows().count, 1)
    }

    /// Closing takes effect at once, so saving or cycling straight afterwards, before
    /// the capture has stopped, leaves the closed preview out.
    func testAClosedPreviewIsLeftOutStraightAway() throws {
        try open(frames)
        let window = try XCTUnwrap(previewWindows().first)

        manager.closeWindow(window)

        XCTAssertFalse(window.isVisible)
        XCTAssertEqual(storage.collectWindows().count, 1)
        XCTAssertEqual(manager.captureCoordinators.count, 1)
    }

    /// Saved previews that cannot be read are kept aside, not overwritten on quit.
    func testUnreadableSavedPreviewsAreKeptAside() throws {
        let unreadable = Data("not windows".utf8)
        Defaults[.storedWindows] = unreadable
        Defaults[.createOnLaunch] = false

        manager.handleWindowsOnLaunch()
        manager.handleWindowsOnQuit()

        XCTAssertEqual(
            UserDefaults.standard.data(forKey: "\(Defaults.Keys.storedWindows.name).unreadable"),
            unreadable)
    }

    /// A first launch, or one with saving turned off: nothing to restore, and
    /// nothing reported as unreadable.
    func testWithNothingSavedNothingIsRestored() {
        XCTAssertEqual(storage.savedWindows(), [])
        XCTAssertNil(
            UserDefaults.standard.data(forKey: "\(Defaults.Keys.storedWindows.name).unreadable"))
    }

    /// A preview's stream is sized in pixels, which depend on the display's scale.
    func testAPreviewsPixelSizeFollowsItsDisplay() throws {
        let window = try manager.createWindow(at: frames[0])
        let scale = window.backingScaleFactor

        XCTAssertEqual(
            WindowManager.pixelSize(of: window),
            CGSize(width: frames[0].width * scale, height: frames[0].height * scale))
    }

    /// Issues #249 and #261.
    func testApplyingALayoutReplacesOpenPreviews() async throws {
        Defaults[.closeWindowsOnApply] = true
        try open(frames)
        let layout = Layout(name: "one", windows: [SavedWindow(frame: frames[1])])

        manager.applyLayout(layout)

        try await waitUntil("only the layout remains") { openFrames == [frames[1]] }
        XCTAssertEqual(manager.captureCoordinators.count, 1)
    }

    func testApplyingALayoutCanKeepOpenPreviews() throws {
        Defaults[.closeWindowsOnApply] = false
        try open([frames[0]])
        manager.applyLayout(Layout(name: "one", windows: [SavedWindow(frame: frames[1])]))
        XCTAssertEqual(openFrames, frames)
    }

    func testPreviewsAreSavedOnQuitAndRestoredOnLaunch() async throws {
        Defaults[.createOnLaunch] = false
        manager.handleWindowsOnLaunch()
        try open(frames)
        manager.handleWindowsOnQuit()
        manager.applyLayout(Layout(name: "empty", windows: []))
        Defaults[.closeWindowsOnApply] = true
        manager.applyLayout(Layout(name: "empty", windows: []))
        try await waitUntil("previews close") { openFrames.isEmpty }

        manager.handleWindowsOnLaunch()

        XCTAssertEqual(openFrames, frames)
    }

    /// Launching without permission never restores the saved previews. Quitting
    /// then must not replace them with whatever happens to be open.
    func testQuittingBeforePreviewsAreRestoredKeepsTheSavedOnes() throws {
        let saved = [SavedWindow(frame: frames[0], source: nil)]
        Defaults[.storedWindows] = try JSONEncoder().encode(saved)
        try open([frames[1]])

        manager.handleWindowsOnQuit()

        XCTAssertEqual(StoredJSON.load([SavedWindow].self, from: .storedWindows), saved)
    }

    /// Launch without permission, then permission is granted later, for instance
    /// from a preview's source list: the saved previews open then.
    func testSavedPreviewsOpenOncePermissionIsGranted() async throws {
        let saved = [SavedWindow(frame: frames[0]), SavedWindow(frame: frames[1])]
        Defaults[.storedWindows] = try JSONEncoder().encode(saved)
        let permission = PermissionManager(accessCheck: {})
        let sources = SourceManager(permissionManager: permission)
        let later = WindowManager(
            previewManager: PreviewManager(sourceManager: sources, permissionManager: permission),
            sourceManager: sources, permissionManager: permission, layoutManager: layouts)
        defer {
            Defaults[.closeWindowsOnApply] = true
            later.applyLayout(Layout(name: "empty", windows: []))
        }

        later.handleWindowsWhenPermitted()
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(later.captureCoordinators.isEmpty, "nothing opens before permission")

        try await permission.ensurePermission()

        try await waitUntil("the saved previews open") { later.captureCoordinators.count == 2 }
        XCTAssertEqual(openFrames, frames)
    }

    func testCreatesOnePreviewOnFirstLaunch() throws {
        manager.handleWindowsOnLaunch()
        XCTAssertEqual(storage.collectWindows().count, 1)
    }

    /// Issue #145. The preview window itself refuses to be placed off every display.
    func testPreviewsCannotBeLeftOffScreen() throws {
        try open([frames[0]])
        let window = try XCTUnwrap(previewWindows().first)

        window.setFrameOrigin(NSPoint(x: 100_000, y: 100_000))
        manager.rescueUnreachableWindows()

        XCTAssertTrue(window.frame.isReachable(in: NSScreen.screens.map(\.frame)))
    }

    func testReachablePreviewsAreLeftAlone() throws {
        try open(frames)
        manager.rescueUnreachableWindows()
        XCTAssertEqual(openFrames, frames)
    }

    /// Issue #261.
    func testClosedPreviewsAreFreed() async throws {
        weak var coordinator: CaptureCoordinator?
        weak var window: NSWindow?
        try autoreleasepool {
            let created = try manager.createWindow(at: frames[0])
            window = created
            coordinator = manager.captureCoordinators.first
        }
        XCTAssertNotNil(coordinator)
        // Let the view appear and start its tasks before closing it.
        try await Task.sleep(nanoseconds: 500_000_000)

        manager.closeWindow(try XCTUnwrap(window))

        try await waitUntil("the capture coordinator is freed") { coordinator == nil }
    }

    /// Issue #245.
    func testDuplicatingAPreviewOffsetsTheCopy() throws {
        let original = try manager.createWindow(at: frames[0])

        manager.duplicateWindow(original)

        XCTAssertEqual(openFrames, [frames[0], frames[0].offsetBy(dx: 25, dy: -25)])
        XCTAssertEqual(manager.captureCoordinators.count, 2)
    }

    func testPreviewsWithoutASourceAreNotCycleTargets() throws {
        try open(frames)
        XCTAssertTrue(manager.cycleTargets().isEmpty)
    }
}

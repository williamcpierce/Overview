import Defaults
import ScreenCaptureKit
import SwiftUI
import XCTest

/// A solid coloured window for previews to capture.
@MainActor
func makeTargetWindow(
    title: String, color: NSColor = .red, size: NSSize = NSSize(width: 640, height: 320),
    at origin: NSPoint = NSPoint(x: 120, y: 120)
) -> NSWindow {
    let window = NSWindow(
        contentRect: NSRect(origin: origin, size: size),
        styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    // The whole window is one color, so pictures of a preview are easy to read.
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.title = title
    window.isReleasedWhenClosed = false
    window.backgroundColor = color
    window.orderFrontRegardless()
    return window
}

/// Runs the real preview stack against windows owned by the test process. macOS
/// lets a process capture its own windows without Screen Recording permission,
/// so nothing here needs it or asks for it.
@MainActor
class LivePreviewTestCase: OverviewTestCase {
    var permission: PermissionManager!
    var sources: SourceManager!
    var previews: PreviewManager!
    var layouts: LayoutManager!
    var manager: WindowManager!
    var focusRequests: [String] = []
    private var targets: [NSWindow] = []

    override func setUp() async throws {
        try await super.setUp()
        guard #available(macOS 14.4, *) else {
            throw XCTSkip("Capturing without permission needs macOS 14.4")
        }
        try XCTSkipIf(
            CGDisplayIsAsleep(CGMainDisplayID()) != 0,
            "The display is asleep, so there is nothing to capture")
        _ = NSApplication.shared
        focusRequests = []
        permission = PermissionManager(accessCheck: {})
        try await permission.ensurePermission()
        sources = SourceManager(
            permissionManager: permission,
            listWindows: { try await SCShareableContent.currentProcess.windows },
            // The app leaves out its own windows, which are all there is to test with.
            sourceFilter: SourceFilterService(ownBundleIdentifier: "none"),
            focus: { [weak self] source in self?.focusRequests.append(source.title ?? "") })
        previews = PreviewManager(sourceManager: sources, permissionManager: permission)
        layouts = LayoutManager()
        manager = WindowManager(
            previewManager: previews, sourceManager: sources,
            permissionManager: permission, layoutManager: layouts)
    }

    override func tearDown() async throws {
        if let manager {
            Defaults[.closeWindowsOnApply] = true
            manager.applyLayout(Layout(name: "empty", windows: []))
            try await waitUntil("previews close") { manager.captureCoordinators.isEmpty }
        }
        targets.forEach { $0.close() }
        targets = []
        try await super.tearDown()
    }

    func openTarget(
        _ title: String, color: NSColor = .red, size: NSSize = NSSize(width: 640, height: 320)
    ) -> NSWindow {
        let window = makeTargetWindow(
            title: title, color: color, size: size,
            at: NSPoint(x: 120 + targets.count * 40, y: 80 + targets.count * 40))
        targets.append(window)
        return window
    }

    /// Destroys a target, as closing a window or quitting its application would.
    /// Merely closing an `NSWindow` that is still referenced only hides it.
    func destroy(_ window: inout NSWindow?) {
        targets.removeAll { $0 === window }
        autoreleasepool {
            window?.close()
            window = nil
        }
    }

    func openPreview(
        at frame: NSRect = NSRect(x: 500, y: 450, width: 360, height: 200)
    ) throws -> NSWindow {
        try manager.createWindow(at: frame)
    }

    // MARK: - Driving the preview's real controls

    private func descendants<View: NSView>(of root: NSView?, as type: View.Type) -> [View] {
        guard let root else { return [] }
        let here = (root as? View).map { [$0] } ?? []
        return here + root.subviews.flatMap { descendants(of: $0, as: type) }
    }

    var offeredTitles: [String] {
        previews.availableSources.compactMap(\.title)
    }

    /// Starts a preview of a listed source. This is the call the source picker
    /// makes; SwiftUI draws the picker itself, so a test cannot operate it.
    func choose(_ title: String, for coordinator: CaptureCoordinator) async throws {
        // By window ID: a hidden window from an earlier run can share the title.
        let target = try XCTUnwrap(targets.last { $0.title == title }, "no target \(title)")
        let windowID = CGWindowID(target.windowNumber)
        func listed() -> SCWindow? {
            previews.availableSources.first { $0.windowID == windowID }
        }

        // Asks again until the new window is visible to capture, so that only the
        // source list tests depend on the list refreshing itself.
        for _ in 0..<100 where listed() == nil {
            await previews.updateAvailableSources()
            if listed() == nil {
                try await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        let source = try XCTUnwrap(listed(), "\(title) is not offered")
        previews.startSourcePreview(captureCoordinator: coordinator, source: source)
    }

    /// The view that handles clicks and owns the right-click menu.
    private func interactionView(in preview: NSWindow) -> NSView? {
        descendants(of: preview.contentView, as: NSView.self).last {
            $0.menu?.item(withTitle: "Edit Mode") != nil
        }
    }

    func chooseMenuItem(_ title: String, in preview: NSWindow) throws {
        let menu = try XCTUnwrap(interactionView(in: preview)?.menu, "no preview menu")
        let index = menu.indexOfItem(withTitle: title)
        XCTAssertGreaterThanOrEqual(index, 0, "no menu item \(title)")
        menu.performActionForItem(at: index)
    }

    func click(_ preview: NSWindow) throws {
        let view = try XCTUnwrap(interactionView(in: preview))
        let event = try XCTUnwrap(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: NSPoint(x: 20, y: 20), modifierFlags: [],
                timestamp: 0, windowNumber: preview.windowNumber, context: nil, eventNumber: 0,
                clickCount: 1, pressure: 1))
        view.mouseDown(with: event)
    }

    // MARK: - Looking at what a preview shows

    /// The share of pixels in a region that are not the given color. The region is
    /// in fractions of the picture, from the top left.
    func share(
        ofPixelsNot expected: NSColor, in image: NSBitmapImageRep, x: ClosedRange<Double>,
        y: ClosedRange<Double>
    ) -> Double {
        var other = 0
        var total = 0
        for column in stride(from: x.lowerBound, through: x.upperBound, by: 0.01) {
            for row in stride(from: y.lowerBound, through: y.upperBound, by: 0.01) {
                total += 1
                if !isMostly(expected, color(in: image, atX: column, y: row))
                    || color(in: image, atX: column, y: row).redComponent < 0.8
                {
                    other += 1
                }
            }
        }
        return Double(other) / Double(total)
    }

    func startShowing(_ title: String, at frame: NSRect? = nil) async throws -> (
        NSWindow, CaptureCoordinator
    ) {
        let before = manager.captureCoordinators.map(ObjectIdentifier.init)
        let preview = try frame.map { try openPreview(at: $0) } ?? openPreview()
        let coordinator = try XCTUnwrap(
            manager.captureCoordinators.first { !before.contains(ObjectIdentifier($0)) })
        try await choose(title, for: coordinator)
        try await waitUntil("video of \(title) arrives", timeout: 10) {
            coordinator.capturedFrame != nil
        }
        return (preview, coordinator)
    }

    /// A picture of the preview window as it is on screen.
    func picture(of preview: NSWindow) async throws -> NSBitmapImageRep {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Needs macOS 14.4") }
        let content = try await SCShareableContent.currentProcess
        let window = try XCTUnwrap(
            content.windows.first { $0.windowID == CGWindowID(preview.windowNumber) })
        let configuration = SCStreamConfiguration()
        configuration.width = Int(preview.frame.width)
        configuration.height = Int(preview.frame.height)
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: window),
            configuration: configuration)
        return NSBitmapImageRep(cgImage: image)
    }

    /// The color at a point given as fractions from the top left.
    func color(in image: NSBitmapImageRep, atX x: Double, y: Double) -> NSColor {
        image.colorAt(
            x: Int(x * Double(image.pixelsWide - 1)), y: Int(y * Double(image.pixelsHigh - 1)))?
            .usingColorSpace(.sRGB) ?? .clear
    }

    func isMostly(_ expected: NSColor, _ actual: NSColor) -> Bool {
        guard actual.alphaComponent > 0.5 else { return false }
        let channels = [actual.redComponent, actual.greenComponent, actual.blueComponent]
        let strongest = channels.indices.max { channels[$0] < channels[$1] }
        switch expected {
        case .red: return strongest == 0 && channels[0] > 0.6 && channels[2] < 0.4
        case .blue: return strongest == 2 && channels[2] > 0.6 && channels[0] < 0.4
        default: return false
        }
    }

    /// Waits until a picture of the preview satisfies the condition.
    func waitForPicture(
        of preview: NSWindow, _ description: String, timeout: TimeInterval = 8,
        file: StaticString = #filePath, line: UInt = #line,
        _ condition: (NSBitmapImageRep) -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            let image = try await picture(of: preview)
            if condition(image) { return }
            if Date() > deadline {
                if let folder = ProcessInfo.processInfo.environment["OVERVIEW_SNAPSHOTS"],
                    let data = image.representation(using: .png, properties: [:])
                {
                    try data.write(
                        to: URL(fileURLWithPath: folder).appendingPathComponent("failed.png"))
                }
                XCTFail("Timed out waiting until \(description)", file: file, line: line)
                return
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
    }
}

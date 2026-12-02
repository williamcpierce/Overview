import Defaults
import SwiftUI
import XCTest

/// Base class for tests. The app's sources are compiled into the test bundle, so
/// "the standard defaults" here belong to the test runner, never to the real app.
@MainActor
class OverviewTestCase: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        // Windows, menus and the color panel need the application object.
        _ = NSApplication.shared
        try resetDefaults()
    }

    override func tearDown() async throws {
        try resetDefaults()
        try await super.tearDown()
    }

    private func resetDefaults() throws {
        let domain = try XCTUnwrap(Bundle.main.bundleIdentifier)
        precondition(
            domain != "io.williampierce.Overview", "Tests must never clear the app's settings")
        UserDefaults.standard.removePersistentDomain(forName: domain)
    }

    /// Waits for work the app does in unstructured tasks or notifications.
    func waitUntil(
        _ description: String,
        timeout: TimeInterval = 5,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ condition: () -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline {
                XCTFail("Timed out waiting until \(description)", file: file, line: line)
                return
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    /// A permission manager that never prompts. Capture stays unavailable.
    func deniedPermissionManager() -> PermissionManager {
        PermissionManager(accessCheck: { throw PermissionError.permissionDenied })
    }

    func renderView(_ view: some View, named name: String, size: NSSize) throws {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.close() }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        host.layoutSubtreeIfNeeded()

        let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        XCTAssertGreaterThan(image.pixelsWide, 0)

        if let folder = ProcessInfo.processInfo.environment["OVERVIEW_SNAPSHOTS"] {
            let data = try XCTUnwrap(image.representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
        }
    }
}

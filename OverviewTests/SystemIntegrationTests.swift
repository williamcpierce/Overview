import ServiceManagement
import SwiftUI
import XCTest

private final class FakeLoginItem: LoginItem {
    var status = SMAppService.Status.notRegistered
    var afterRegistering = SMAppService.Status.enabled
    var failure: Error?

    func register() throws {
        if let failure { throw failure }
        status = afterRegistering
    }

    func unregister() throws {
        if let failure { throw failure }
        status = .notRegistered
    }
}

/// Issue #181. The real registration is left to a hand check, since running it
/// here would add the test runner to the user's login items.
@MainActor
final class LaunchAtLoginTests: XCTestCase {
    func testTurningOnAndOff() {
        let item = FakeLoginItem()
        let login = LaunchAtLogin(item: item)
        XCTAssertFalse(login.isOn)

        login.set(true)
        XCTAssertTrue(login.isOn)
        XCTAssertFalse(login.needsApproval)

        login.set(false)
        XCTAssertFalse(login.isOn)
    }

    func testAwaitingApprovalShowsAsOnWithAWayToAllowIt() {
        let item = FakeLoginItem()
        item.afterRegistering = .requiresApproval
        let login = LaunchAtLogin(item: item)

        login.set(true)

        XCTAssertTrue(login.isOn)
        XCTAssertTrue(login.needsApproval)
    }

    func testAFailureLeavesTheToggleOff() {
        let item = FakeLoginItem()
        item.failure = CocoaError(.fileNoSuchFile)
        let login = LaunchAtLogin(item: item)

        login.set(true)

        XCTAssertFalse(login.isOn)
    }

    func testReflectsChangesMadeInSystemSettings() {
        let item = FakeLoginItem()
        let login = LaunchAtLogin(item: item)

        item.status = .enabled
        login.refresh()

        XCTAssertTrue(login.isOn)
    }
}

/// Issue #235, with the real settings window contents. Where SwiftUI's color well
/// itself opens still needs a look by hand.
@MainActor
final class ColorPanelTests: OverviewTestCase {
    func testOpeningSettingsPutsTheColorPanelBesideAndAboveThem() async throws {
        _ = NSApplication.shared
        let permission = deniedPermissionManager()
        let sources = SourceManager(permissionManager: permission)
        let previews = PreviewManager(sourceManager: sources, permissionManager: permission)
        let layouts = LayoutManager()
        let windows = WindowManager(
            previewManager: previews, sourceManager: sources,
            permissionManager: permission, layoutManager: layouts)
        let shortcuts = ShortcutManager(sourceManager: sources, previewManager: previews)
        let updates = UpdateManager(startingUpdater: false)
        let view = SettingsView(
            sourceManager: sources,
            settingsManager: SettingsManager(
                updateManager: updates, layoutManager: layouts, shortcutManager: shortcuts),
            updateManager: updates, windowManager: windows, layoutManager: layouts,
            shortcutManager: shortcuts)

        // The style SwiftUI gives the settings window, which is how the app finds it.
        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 432, height: 500),
            styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: view)
        window.orderFrontRegardless()

        let panel = NSColorPanel.shared
        try await waitUntil("the panel is raised") { panel.level == window.level + 1 }
        XCTAssertEqual(window.level, .statusBar + 2)
        XCTAssertFalse(window.frame.intersects(panel.frame), "the panel is beside the window")
    }
}

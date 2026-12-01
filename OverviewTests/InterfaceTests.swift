import Defaults
import SwiftUI
import XCTest

/// Builds and lays out the screens that need no updater. Set
/// TEST_RUNNER_OVERVIEW_SNAPSHOTS to a folder to also write them as images.
@MainActor
final class InterfaceTests: OverviewTestCase {
    func testSettingsTabsAndSetupRender() throws {
        let permission = deniedPermissionManager()
        let sources = SourceManager(permissionManager: permission)
        let previews = PreviewManager(sourceManager: sources, permissionManager: permission)
        let layouts = LayoutManager()
        let windows = WindowManager(
            previewManager: previews, sourceManager: sources,
            permissionManager: permission, layoutManager: layouts)
        let shortcuts = ShortcutManager(sourceManager: sources, previewManager: previews)
        let size = NSSize(width: 560, height: 800)

        try renderView(PreviewSettingsTab(), named: "previews", size: size)
        try renderView(WindowSettingsTab(), named: "windows", size: size)
        try renderView(OverlaySettingsTab(), named: "overlays", size: size)
        try renderView(
            LayoutSettingsTab(windowManager: windows, layoutManager: layouts),
            named: "layouts", size: size)
        try renderView(
            ShortcutSettingsTab(shortcutManager: shortcuts, sourceManager: sources),
            named: "shortcuts", size: size)
        try renderView(
            OnboardingView(coordinator: OnboardingCoordinator()), named: "setup",
            size: NSSize(width: 500, height: 320))
    }
}

@MainActor
final class SetupScreenTests: OverviewTestCase {
    func testEverySetupScreenAndTheJSONEditorRender() throws {
        let size = NSSize(width: 500, height: 320)
        for screen in 0...2 {
            try renderView(
                OnboardingView(coordinator: OnboardingCoordinator(), startingAt: screen),
                named: "setup-\(screen)", size: size)
        }
        try renderView(
            JSONEditorSheet(
                title: "Example", message: "What saving does.", text: .constant("[]"),
                error: "Example problem", onCancel: {}, onSave: {}),
            named: "json-editor", size: size)
    }
}

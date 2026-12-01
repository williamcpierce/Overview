import Defaults
import SwiftUI
import XCTest

@MainActor
final class SettingsTests: OverviewTestCase {
    private var sources: SourceManager!
    private var windows: WindowManager!
    private var layouts: LayoutManager!
    private var shortcuts: ShortcutManager!
    private var updates: UpdateManager!
    private var settings: SettingsManager!

    override func setUp() async throws {
        try await super.setUp()
        _ = NSApplication.shared
        let permission = deniedPermissionManager()
        sources = SourceManager(permissionManager: permission)
        let previews = PreviewManager(sourceManager: sources, permissionManager: permission)
        layouts = LayoutManager()
        windows = WindowManager(
            previewManager: previews, sourceManager: sources,
            permissionManager: permission, layoutManager: layouts)
        shortcuts = ShortcutManager(sourceManager: sources, previewManager: previews)
        updates = UpdateManager(startingUpdater: false)
        settings = SettingsManager(layoutManager: layouts, shortcutManager: shortcuts)
    }

    /// Every preference, as stored.
    private var preferences: [String: String] {
        Dictionary(
            uniqueKeysWithValues: Defaults.Keys.preferenceNames.map {
                ($0, String(describing: UserDefaults.standard.object(forKey: $0)))
            })
    }

    /// A setting declared but left off the list would survive "Reset All Settings".
    func testEveryDeclaredSettingIsListed() throws {
        /// Stored data that is reset by its owner, not as a preference.
        let notPreferences: Set<String> = ["storedWindows", "storedShortcuts", "storedLayouts"]
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Overview")
        let declaration = try NSRegularExpression(
            pattern: #"static let (\w+) = Key<[^>]*(?:>)?\??>?\(\s*"([^"]+)""#)
        var declared: [String: String] = [:]
        let files = try XCTUnwrap(FileManager.default.enumerator(atPath: sources.path))
        for case let path as String in files where path.hasSuffix("Keys.swift") {
            let text = try String(contentsOf: sources.appendingPathComponent(path), encoding: .utf8)
            for match in declaration.matches(
                in: text, range: NSRange(text.startIndex..., in: text))
            {
                let name = String(text[try XCTUnwrap(Range(match.range(at: 1), in: text))])
                declared[name] = String(text[try XCTUnwrap(Range(match.range(at: 2), in: text))])
            }
        }
        XCTAssertGreaterThan(declared.count, 30, "the declarations were not read")

        let missing = declared.filter {
            !notPreferences.contains($0.key)
                && !Defaults.Keys.preferenceNames.contains($0.value)
        }

        XCTAssertEqual(missing.keys.sorted(), [])
    }

    func testResetRestoresEverySetting() throws {
        settings.resetAllSettings()
        let pristine = preferences

        Defaults[.windowOpacity] = 0.5
        Defaults[.defaultWindowWidth] = 500
        Defaults[.defaultWindowHeight] = 500
        Defaults[.windowShadowEnabled] = false
        Defaults[.syncAspectRatio] = false
        Defaults[.aspectAdjustsWidth] = true
        Defaults[.keepPreviewsOnTop] = false
        Defaults[.managedByMissionControl] = false
        Defaults[.createOnLaunch] = false
        Defaults[.closeOnCaptureStop] = true
        Defaults[.assignPreviewsToAllDesktops] = true
        Defaults[.saveWindowsOnQuit] = false
        Defaults[.restoreWindowsOnLaunch] = false
        Defaults[.focusBorderEnabled] = false
        Defaults[.focusBorderWidth] = 9
        Defaults[.focusBorderColor] = .red
        Defaults[.sourceTitleEnabled] = false
        Defaults[.sourceTitleFontSize] = 20
        Defaults[.sourceTitleBackgroundOpacity] = 1
        Defaults[.sourceTitleAtTop] = false
        Defaults[.sourceTitleAlignment] = .right
        Defaults[.sourceTitleType] = .appName
        Defaults[.launchLayoutUUID] = UUID()
        Defaults[.closeWindowsOnApply] = false
        Defaults[.captureFrameRate] = 60
        Defaults[.hideInactiveApplications] = true
        Defaults[.hideActiveWindow] = true
        Defaults[.filterMode] = FilterMode.allowlist
        Defaults[.appFilterNames] = ["App"]
        Defaults[.titleFilterTerms] = ["Term"]
        Defaults[.groupSourcesByApplication] = false
        Defaults[.sourceIconEnabled] = true
        Defaults[.slowHiddenPreviews] = true
        Defaults[.enableBetaUpdates] = true
        Defaults[.rememberPreviewSources] = false
        _ = layouts.createLayout(name: "Layout")
        _ = shortcuts.shortcutStorage.createShortcut(windowTitles: ["One"])
        XCTAssertEqual(
            preferences.filter { $0.value == pristine[$0.key] }.keys.sorted(), [],
            "each setting must differ before the reset")

        settings.resetAllSettings()

        XCTAssertEqual(preferences, pristine)
        XCTAssertTrue(layouts.layouts.isEmpty)
        XCTAssertTrue(shortcuts.shortcutStorage.shortcuts.isEmpty)
    }

    func testTheWholeSettingsWindowRenders() throws {
        let view = SettingsView(
            sourceManager: sources, settingsManager: settings, updateManager: updates,
            windowManager: windows, layoutManager: layouts, shortcutManager: shortcuts)

        try renderView(view, named: "settings", size: NSSize(width: 432, height: 640))
    }

    /// Issue #238: leaving Mission Control over a full screen application switched
    /// to the desktop where Settings was open.
    func testSettingsMovesToTheDesktopInUseAboveThePreviews() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false

        SettingsView.configure(window)

        XCTAssertTrue(window.collectionBehavior.contains(.moveToActiveSpace))
        XCTAssertFalse(window.collectionBehavior.contains(.canJoinAllSpaces))
        XCTAssertGreaterThan(window.level.rawValue, NSWindow.Level.statusBar.rawValue + 1)
    }

    /// The Dock icon goes once the last settings window closes, so the settings
    /// window must be told apart from previews and the setup window. Issue #420.
    func testTheSettingsWindowIsRecognised() throws {
        let rect = NSRect(x: 0, y: 0, width: 100, height: 100)
        let settings = NSWindow(
            contentRect: rect, styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: false)
        let named = NSWindow(
            contentRect: rect, styleMask: [.titled], backing: .buffered, defer: false)
        named.setFrameAutosaveName("com_apple_SwiftUI_Settings_window")
        let preview = try WindowServices.shared.windowConfiguration.createWindow(with: rect)
        let setup = OnboardingWindow(
            contentRect: rect, styleMask: [.fullSizeContentView], backing: .buffered,
            defer: false)
        for window in [settings, named, preview, setup] { window.isReleasedWhenClosed = false }

        XCTAssertTrue(settings.isSettingsWindow, "by its style")
        XCTAssertTrue(named.isSettingsWindow, "by the name SwiftUI gives it")
        XCTAssertFalse(preview.isSettingsWindow)
        XCTAssertFalse(setup.isSettingsWindow)
    }

    func testSourceAndUpdateTabsRender() throws {
        let size = NSSize(width: 560, height: 800)
        try renderView(
            SourceSettingsTab(), named: "sources", size: size)
        try renderView(UpdateSettingsTab(updateManager: updates), named: "updates", size: size)
    }
}

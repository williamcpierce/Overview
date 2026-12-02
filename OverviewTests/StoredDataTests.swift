import Combine
import Defaults
import KeyboardShortcuts
import ScreenCaptureKit
import Sparkle
import XCTest

/// Settings written by earlier releases must survive an upgrade.
@MainActor
final class StoredDataTests: OverviewTestCase {
    /// As written by v1.2.1 and earlier, before shortcuts could be disabled.
    private let shortcutsFromBeforeDisabling = Data(
        """
        [{"id":"11111111-1111-1111-1111-111111111111","windowTitles":["EVE - One"],
          "shortcutName":"windowShortcut_A"}]
        """.utf8)

    /// Issues #248 and #364: settings lost on upgrade.
    func testShortcutsSavedByOlderVersionsStillLoad() throws {
        Defaults[.storedShortcuts] = shortcutsFromBeforeDisabling

        let shortcuts = ShortcutStorage().shortcuts

        XCTAssertEqual(shortcuts.map(\.windowTitles), [["EVE - One"]])
        XCTAssertEqual(shortcuts.first?.isEnabled, true)
        XCTAssertEqual(
            shortcuts.first?.id, UUID(uuidString: "11111111-1111-1111-1111-111111111111"))
    }

    /// Unreadable data must not be lost when the next change overwrites it.
    func testUnreadableShortcutsAreSetAside() {
        let garbled = Data("not json".utf8)
        Defaults[.storedShortcuts] = garbled

        let storage = ShortcutStorage()
        _ = storage.createShortcut(windowTitles: ["New"])

        XCTAssertEqual(UserDefaults.standard.data(forKey: "storedShortcuts.unreadable"), garbled)
    }

    func testUnreadableLayoutsAreSetAside() {
        let garbled = Data("[{\"nope\":1}]".utf8)
        Defaults[.storedLayouts] = garbled

        let manager = LayoutManager()
        _ = manager.createLayout(name: "New")

        XCTAssertEqual(UserDefaults.standard.data(forKey: "storedLayouts.unreadable"), garbled)
    }
}

/// Long-lived services must not keep short-lived objects alive.
@MainActor
final class ReleaseTests: OverviewTestCase {
    /// Issues #249 and #261: managers released.
    func testManagersAreReleased() async throws {
        weak var sources: SourceManager?
        weak var previews: PreviewManager?
        weak var windows: WindowManager?
        weak var shortcuts: ShortcutManager?
        do {
            let permission = deniedPermissionManager()
            let source = SourceManager(permissionManager: permission)
            let preview = PreviewManager(sourceManager: source, permissionManager: permission)
            let window = WindowManager(
                previewManager: preview, sourceManager: source,
                permissionManager: permission, layoutManager: LayoutManager())
            let shortcut = ShortcutManager(sourceManager: source, previewManager: preview)
            (sources, previews, windows, shortcuts) = (source, preview, window, shortcut)
        }

        try await waitUntil("every manager is released") {
            sources == nil && previews == nil && windows == nil && shortcuts == nil
        }
    }
}

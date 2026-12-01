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

/// Capture requests that overlap.
@MainActor
final class CaptureRaceTests: OverviewTestCase {
    private var streamsOpened = 0

    private func slowCoordinator() -> CaptureCoordinator {
        let permission = deniedPermissionManager()
        return CaptureCoordinator(
            sourceManager: SourceManager(permissionManager: permission),
            streamSource: { [unowned self] in
                streamsOpened += 1
                try await Task.sleep(nanoseconds: 200_000_000)
                return AsyncThrowingStream { _ in }
            })
    }

    /// A preview closed while its capture was starting must not keep capturing.
    func testStoppingWhileACaptureStartsCancelsIt() async throws {
        let capture = slowCoordinator()
        let starting = Task { try await capture.startCapture() }
        try await waitUntil("the stream is being opened") { self.streamsOpened == 1 }

        await capture.stopCapture()
        try await starting.value

        XCTAssertFalse(capture.isCapturing)
    }

    func testAskingTwiceOpensOneStream() async throws {
        let capture = slowCoordinator()

        async let first: Void = capture.startCapture()
        async let second: Void = capture.startCapture()
        _ = try await (first, second)

        XCTAssertEqual(streamsOpened, 1)
        XCTAssertTrue(capture.isCapturing)
        await capture.stopCapture()
    }

    func testCaptureCanStartAgainAfterBeingCancelled() async throws {
        let capture = slowCoordinator()
        let starting = Task { try await capture.startCapture() }
        try await waitUntil("the stream is being opened") { self.streamsOpened == 1 }
        await capture.stopCapture()
        try await starting.value

        try await capture.startCapture()

        XCTAssertTrue(capture.isCapturing)
        await capture.stopCapture()
    }
}

/// Importing layouts from the JSON editor.
@MainActor
final class LayoutImportTests: OverviewTestCase {
    private let window = SavedWindow(frame: NSRect(x: 1, y: 2, width: 300, height: 200))

    func testAKeptNameKeepsItsIdentityAndLaunchSetting() throws {
        let manager = LayoutManager()
        let kept = try XCTUnwrap(manager.createLayout(name: "Mining"))
        _ = manager.createLayout(name: "Old")
        Defaults[.launchLayoutUUID] = kept.id

        manager.replaceLayouts(with: [
            LayoutJSON(name: "mining", windows: [window]),
            LayoutJSON(name: "New", windows: []),
        ])

        XCTAssertEqual(manager.layouts.map(\.name), ["mining", "New"])
        XCTAssertEqual(manager.layouts.first?.id, kept.id)
        XCTAssertEqual(manager.layouts.first?.windows, [window])
        XCTAssertEqual(Defaults[.launchLayoutUUID], kept.id)
        XCTAssertEqual(LayoutManager().layouts, manager.layouts, "and is saved")
    }

    func testRemovingTheLaunchLayoutClearsTheSetting() throws {
        let manager = LayoutManager()
        let gone = try XCTUnwrap(manager.createLayout(name: "Gone"))
        Defaults[.launchLayoutUUID] = gone.id

        manager.replaceLayouts(with: [])

        XCTAssertNil(Defaults[.launchLayoutUUID])
    }

    func testRejectedImports() {
        let named = { LayoutJSON(name: $0, windows: []) }
        XCTAssertNil(LayoutManager.problem(importing: [named("a"), named("b")]))
        XCTAssertNotNil(LayoutManager.problem(importing: [named("")]))
        XCTAssertNotNil(LayoutManager.problem(importing: [named("a"), named("A")]))
    }

    func testCurlyQuotesAreStraightened() {
        XCTAssertEqual("[\u{201C}a\u{201D}]".withStraightQuotes, "[\"a\"]")
    }
}

@MainActor
final class PermissionRequestTests: OverviewTestCase {
    /// A second caller must wait for the answer, not carry on as if allowed.
    func testCallersShareOneRequest() async throws {
        var requests = 0
        let manager = PermissionManager(accessCheck: {
            requests += 1
            try await Task.sleep(nanoseconds: 200_000_000)
            throw PermissionError.permissionDenied
        })

        let first = Task { try await manager.ensurePermission() }
        let second = Task { try await manager.ensurePermission() }

        for attempt in [first, second] {
            do {
                try await attempt.value
                XCTFail("neither caller was given permission")
            } catch {}
        }
        XCTAssertEqual(requests, 1)
    }
}

/// Issue #291.
final class UpdateChannelTests: XCTestCase {
    func testBetaChannelIsOfferedOnlyOnRequest() {
        let channels = UpdateChannels()
        let updater = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: channels, userDriverDelegate: nil
        ).updater
        defer { Defaults.reset(.enableBetaUpdates) }

        Defaults[.enableBetaUpdates] = false
        XCTAssertEqual(channels.allowedChannels(for: updater), [])
        Defaults[.enableBetaUpdates] = true
        XCTAssertEqual(channels.allowedChannels(for: updater), ["beta"])
    }
}

/// Long-lived services must not keep short-lived objects alive.
@MainActor
final class ReleaseTests: OverviewTestCase {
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

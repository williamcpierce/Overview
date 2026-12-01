import Defaults
import KeyboardShortcuts
import XCTest

/// Mimics the library: handlers accumulate and disabled names stay disabled.
@MainActor
private final class FakeHotkeyRegistry: HotkeyRegistry {
    var handlers: [KeyboardShortcuts.Name: [() -> Void]] = [:]
    var releaseHandlers: [KeyboardShortcuts.Name: [() -> Void]] = [:]
    var disabled: Set<KeyboardShortcuts.Name> = []

    func enable(_ name: KeyboardShortcuts.Name) { disabled.remove(name) }
    func disable(_ name: KeyboardShortcuts.Name) { disabled.insert(name) }
    func removeHandler(for name: KeyboardShortcuts.Name) { handlers[name] = nil }
    func onKeyDown(for name: KeyboardShortcuts.Name, action: @escaping () -> Void) {
        handlers[name, default: []].append(action)
    }
    func onKeyUp(for name: KeyboardShortcuts.Name, action: @escaping () -> Void) {
        releaseHandlers[name, default: []].append(action)
    }
}

@MainActor
final class ShortcutTests: OverviewTestCase {
    private var registry: FakeHotkeyRegistry!
    private var manager: ShortcutManager!
    private var previews: PreviewManager!

    override func setUp() async throws {
        try await super.setUp()
        registry = FakeHotkeyRegistry()
        manager = makeManager(registry: registry)
    }

    private func makeManager(registry: HotkeyRegistry) -> ShortcutManager {
        let permission = deniedPermissionManager()
        let sources = SourceManager(permissionManager: permission)
        previews = PreviewManager(sourceManager: sources, permissionManager: permission)
        return ShortcutManager(
            sourceManager: sources, previewManager: previews, registry: registry)
    }

    private var storage: ShortcutStorage { manager.shortcutStorage }

    func testEachShortcutKeepsOneHandlerAcrossListChanges() throws {
        let first = try XCTUnwrap(storage.createShortcut(windowTitles: ["One"]))
        let second = try XCTUnwrap(storage.createShortcut(windowTitles: ["Two"]))
        storage.updateShortcut(id: second.id, windowTitles: ["Two", "Three"])
        _ = storage.createShortcut(windowTitles: ["Four"])

        XCTAssertEqual(registry.handlers[first.shortcutName]?.count, 1)
        XCTAssertEqual(registry.handlers[second.shortcutName]?.count, 1)
    }

    func testReenablingAShortcutMakesItWorkAgain() throws {
        let shortcut = try XCTUnwrap(storage.createShortcut(windowTitles: ["One"]))

        storage.updateShortcut(id: shortcut.id, isEnabled: false)
        XCTAssertTrue(registry.disabled.contains(shortcut.shortcutName))

        storage.updateShortcut(id: shortcut.id, isEnabled: true)
        XCTAssertFalse(registry.disabled.contains(shortcut.shortcutName))
        XCTAssertEqual(registry.handlers[shortcut.shortcutName]?.count, 1)
    }

    /// The same regression, checked against the real library.
    func testReenablingAShortcutRegistersItWithTheLibrary() throws {
        let manager = makeManager(registry: SystemHotkeyRegistry())
        let shortcut = try XCTUnwrap(
            manager.shortcutStorage.createShortcut(windowTitles: ["One"]))
        let name = shortcut.shortcutName
        defer { KeyboardShortcuts.reset(name) }
        KeyboardShortcuts.setShortcut(
            .init(.f19, modifiers: [.control, .option, .command]), for: name)
        XCTAssertTrue(KeyboardShortcuts.isEnabled(for: name))

        manager.shortcutStorage.updateShortcut(id: shortcut.id, isEnabled: false)
        XCTAssertFalse(KeyboardShortcuts.isEnabled(for: name))

        manager.shortcutStorage.updateShortcut(id: shortcut.id, isEnabled: true)
        XCTAssertTrue(KeyboardShortcuts.isEnabled(for: name))
    }

    func testBuiltInShortcutsAreRegistered() {
        for name: KeyboardShortcuts.Name in [
            .toggleHideAllPreviews, .cyclePreviewsForward, .cyclePreviewsBackward,
            .holdToEditPreviews,
        ] {
            XCTAssertEqual(registry.handlers[name]?.count, 1, name.rawValue)
        }
    }

    func testCycleShortcutsFocusPreviewsInOrder() async throws {
        var focused: [pid_t] = []
        manager.cycleTargets = {
            [10, 20, 30].map { pid in CycleTarget(processID: pid) { focused.append(pid) } }
        }

        registry.handlers[.cyclePreviewsForward]?.first?()
        try await waitUntil("forward cycles") { focused.count == 1 }
        registry.handlers[.cyclePreviewsBackward]?.first?()
        try await waitUntil("backward cycles") { focused.count == 2 }

        // Nothing from the list has focus, so each direction starts at its own end.
        XCTAssertEqual(focused, [10, 30])
    }

    /// Issue #168.
    func testHoldingTheEditShortcutEditsOnlyWhileHeld() async throws {
        for wasEditing in [false, true] {
            previews.editModeEnabled = wasEditing

            registry.handlers[.holdToEditPreviews]?.first?()
            // Key repeat must not forget the state from before the first press.
            registry.handlers[.holdToEditPreviews]?.first?()
            try await waitUntil("editing starts") { previews.editModeEnabled }
            try await Task.sleep(nanoseconds: 50_000_000)
            registry.releaseHandlers[.holdToEditPreviews]?.first?()
            try await Task.sleep(nanoseconds: 50_000_000)

            XCTAssertEqual(previews.editModeEnabled, wasEditing)
        }
    }

    func testShortcutsPersistAndReset() throws {
        let shortcut = try XCTUnwrap(storage.createShortcut(windowTitles: ["One", "Two"]))
        XCTAssertEqual(ShortcutStorage().shortcuts.map(\.windowTitles), [["One", "Two"]])

        storage.deleteShortcut(id: shortcut.id)
        XCTAssertTrue(ShortcutStorage().shortcuts.isEmpty)

        _ = storage.createShortcut(windowTitles: ["Three"])
        manager.resetShortcuts()
        XCTAssertTrue(storage.shortcuts.isEmpty)
    }

    func testTitleOrderWalksOnFromTheFocusedWindow() {
        let titles = ["a", "b", "c"]
        XCTAssertEqual(ShortcutManager.focusOrder(of: titles, after: nil), titles)
        XCTAssertEqual(ShortcutManager.focusOrder(of: titles, after: "x"), titles)
        XCTAssertEqual(ShortcutManager.focusOrder(of: titles, after: "a"), ["b", "c", "a"])
        XCTAssertEqual(ShortcutManager.focusOrder(of: titles, after: "c"), ["a", "b", "c"])
        XCTAssertEqual(ShortcutManager.focusOrder(of: ["a"], after: "a"), ["a"])
    }
}

final class PreviewCycleTests: XCTestCase {
    private func targets(_ ids: [pid_t]) -> [CycleTarget] {
        ids.map { CycleTarget(processID: $0, focus: {}) }
    }

    private func next(_ ids: [pid_t], _ focused: pid_t?, forward: Bool = true) -> pid_t? {
        PreviewCycle.nextTarget(in: targets(ids), focusedProcessID: focused, forward: forward)?
            .processID
    }

    func testCyclesAndWrapsInBothDirections() {
        XCTAssertEqual(next([1, 2, 3], 1), 2)
        XCTAssertEqual(next([1, 2, 3], 3), 1)
        XCTAssertEqual(next([1, 2, 3], 1, forward: false), 3)
        XCTAssertEqual(next([1, 2, 3], 2, forward: false), 1)
    }

    func testStartsAtAnEndWhenFocusIsElsewhere() {
        XCTAssertEqual(next([1, 2, 3], 9), 1)
        XCTAssertEqual(next([1, 2, 3], nil, forward: false), 3)
        XCTAssertNil(next([], 1))
    }

    func testSeveralPreviewsOfOneApplicationDoNotTrapTheCycle() {
        XCTAssertEqual(next([1, 1, 2], 1), 2)
        XCTAssertEqual(next([1, 2, 1], 2), 1)
    }
}

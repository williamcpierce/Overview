import Defaults
import KeyboardShortcuts
import SwiftUI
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

    func testShortcutsKeepTheirKeysThroughJSON() throws {
        let kept = try XCTUnwrap(storage.createShortcut(windowTitles: ["One"]))
        let removed = try XCTUnwrap(storage.createShortcut(windowTitles: ["Two"]))
        let edited = storage.exportJSON()
            .replacingOccurrences(of: "\"One\"", with: "\"One\", \"Three\"")
        XCTAssertNil(storage.importJSON(edited))

        var entries = try ShortcutJSON.entries(fromText: storage.exportJSON())
        entries.removeAll { $0.id == removed.id }
        entries.append(ShortcutJSON(windowTitles: ["New"], isEnabled: false))
        storage.replaceShortcuts(with: entries)

        XCTAssertEqual(storage.shortcuts.map(\.windowTitles), [["One", "Three"], ["New"]])
        XCTAssertEqual(storage.shortcuts.first?.shortcutName, kept.shortcutName)
        XCTAssertEqual(storage.shortcuts.last?.isEnabled, false)
        XCTAssertNotEqual(storage.shortcuts.last?.shortcutName, removed.shortcutName)
    }

    func testBadShortcutJSONChangesNothing() throws {
        _ = try XCTUnwrap(storage.createShortcut(windowTitles: ["Keep"]))

        XCTAssertNotNil(storage.importJSON("{"))
        XCTAssertNotNil(storage.importJSON(#"[{"windowTitles":[]}]"#))
        XCTAssertNotNil(storage.importJSON(#"[{"windowTitles":[""]}]"#))

        XCTAssertEqual(storage.shortcuts.map(\.windowTitles), [["Keep"]])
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

/// Issue #183.
final class ShortcutTargetMatchingTests: XCTestCase {
    private func window(_ title: String, owner: String, pid: pid_t, layer: Int = 0)
        -> [CFString: Any]
    {
        [
            kCGWindowName: title, kCGWindowOwnerName: owner, kCGWindowOwnerPID: pid,
            kCGWindowLayer: layer,
        ]
    }

    private func match(_ title: String, in windows: [[CFString: Any]]) -> pid_t? {
        SourceFocusService.processID(matching: title, in: windows)
    }

    func testAWindowTitleWinsOverAnApplicationName() {
        let windows = [
            window("Start Page", owner: "Notes", pid: 1),
            window("Notes", owner: "Safari", pid: 2),
        ]
        XCTAssertEqual(match("Notes", in: windows), 2)
        XCTAssertEqual(match("Safari", in: windows), 2)
        XCTAssertEqual(match("Start Page", in: windows), 1)
    }

    func testOnlyOrdinaryWindowsMatchByApplicationName() {
        let windows = [window("", owner: "Clock", pid: 3, layer: 25)]
        XCTAssertNil(match("Clock", in: windows))
        XCTAssertNil(match("", in: windows))
        XCTAssertNil(match("Missing", in: windows))
    }
}

final class ShortcutTitlesTests: XCTestCase {
    func testCommaSeparatedEntry() {
        XCTAssertEqual(
            ShortcutTitles.list(fromCommaSeparated: " EVE - One ,, EVE - Two,"),
            ["EVE - One", "EVE - Two"])
        XCTAssertTrue(ShortcutTitles.list(fromCommaSeparated: " , ").isEmpty)
    }

    func testJSONRoundTripAndCurlyQuotes() throws {
        let titles = ["a, with a comma", "b"]
        XCTAssertEqual(try ShortcutTitles.list(fromJSON: ShortcutTitles.json(for: titles)), titles)
        XCTAssertEqual(try ShortcutTitles.list(fromJSON: "[\u{201C}a\u{201D}]"), ["a"])
    }

    func testShortcutJSONNeedsOnlyTitles() throws {
        let entries = try ShortcutJSON.entries(fromText: #"[{"windowTitles":["a"]}]"#)
        XCTAssertEqual(entries, [ShortcutJSON(windowTitles: ["a"])])

        let id = UUID().uuidString
        XCTAssertThrowsError(
            try ShortcutJSON.entries(
                fromText:
                    #"[{"id":"\#(id)","windowTitles":["a"]},{"id":"\#(id)","windowTitles":["b"]}]"#
            )
        ) { XCTAssertEqual($0 as? ShortcutJSON.Problem, .repeatedID) }
    }

    func testRejectedJSON() {
        func problem(_ text: String) -> ShortcutTitles.Problem? {
            do {
                _ = try ShortcutTitles.list(fromJSON: text)
                return nil
            } catch {
                return error as? ShortcutTitles.Problem
            }
        }
        XCTAssertEqual(problem("[]"), .empty)
        XCTAssertEqual(problem(#"[""]"#), .blankTitle)
        guard case .notJSON = problem("nonsense") else { return XCTFail("expected a parse error") }
    }
}

/// Issue #393.
final class TitleListTests: XCTestCase {
    func testAddingRemovingAndReordering() {
        var list = TitleList(["a", "b", "c"])
        let ids = list.entries.map(\.id)

        list.move(ids[2], by: -1)
        XCTAssertEqual(list.titles, ["a", "c", "b"])
        list.move(ids[0], by: -1)
        list.move(ids[1], by: 1)
        XCTAssertEqual(list.titles, ["a", "c", "b"], "moves past the ends are ignored")

        list.remove(ids[0])
        list.add("d, with a comma")
        XCTAssertEqual(list.titles, ["c", "b", "d, with a comma"])
    }

    func testEmptyRowsAreNotSaved() {
        var list = TitleList([" a ", ""])
        list.add("   ")
        XCTAssertEqual(list.titles, ["a"])
        XCTAssertTrue(list.canSave)
        XCTAssertFalse(TitleList([""]).canSave)
    }
}

@MainActor
final class TitleEditorTests: OverviewTestCase {
    func testTheEditorRenders() throws {
        try renderView(
            ShortcutTitlesEditor(titles: ["EVE - One", "EVE - Two"], sources: []) { _ in }
                .background(Color(NSColor.windowBackgroundColor)),
            named: "title-editor", size: NSSize(width: 400, height: 360))
    }
}

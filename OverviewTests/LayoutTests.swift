import Combine
import Defaults
import KeyboardShortcuts
import ScreenCaptureKit
import Sparkle
import SwiftUI
import XCTest

@MainActor
final class LayoutTests: OverviewTestCase {
    /// Issue #351: layout names are unique.
    func testLayoutsPersistAndNamesStayUnique() throws {
        let manager = LayoutManager()
        let mining = try XCTUnwrap(manager.createLayout(name: "Mining"))
        XCTAssertNil(manager.createLayout(name: "mining"), "names ignore case")
        XCTAssertEqual(LayoutManager().layouts.map(\.name), ["Mining"])

        _ = try XCTUnwrap(manager.createLayout(name: "Combat"))
        manager.updateLayout(id: mining.id, name: "combat")
        XCTAssertEqual(manager.layouts.map(\.name), ["Mining", "Combat"])

        manager.updateLayout(id: mining.id, name: "Hauling")
        XCTAssertEqual(LayoutManager().layouts.map(\.name), ["Hauling", "Combat"])
    }

    /// Issues #361 and #391: names may contain spaces, and stay unique with them.
    func testLayoutNamesCanContainSpaces() throws {
        let manager = LayoutManager()
        _ = try XCTUnwrap(manager.createLayout(name: "Mining Fleet"))
        XCTAssertNil(manager.createLayout(name: "mining fleet"), "still unique")
        XCTAssertNotNil(manager.createLayout(name: "Mining"), "a prefix is a different name")
        XCTAssertEqual(LayoutManager().layouts.map(\.name), ["Mining Fleet", "Mining"])
    }

    func testDeletingTheLaunchLayoutClearsIt() throws {
        let manager = LayoutManager()
        let layout = try XCTUnwrap(manager.createLayout(name: "Launch"))
        Defaults[.launchLayoutUUID] = layout.id
        XCTAssertNotNil(manager.launchLayout)

        manager.deleteLayout(id: layout.id)
        XCTAssertNil(Defaults[.launchLayoutUUID])
        XCTAssertNil(manager.launchLayout)
    }

    func testResetRemovesLayouts() throws {
        let manager = LayoutManager()
        _ = manager.createLayout(name: "One")
        manager.resetToDefaults()
        XCTAssertTrue(LayoutManager().layouts.isEmpty)
    }

    /// Layouts saved by earlier releases must keep loading.
    func testStoredWindowFormatIsUnchanged() throws {
        let stored = Data(#"[{"x":10,"y":20,"width":288,"height":162}]"#.utf8)
        let windows = try JSONDecoder().decode([SavedWindow].self, from: stored)
        XCTAssertEqual(windows.map(\.frame), [NSRect(x: 10, y: 20, width: 288, height: 162)])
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
final class LayoutJSONTests: OverviewTestCase {
    func testExportThenImportChangesNothing() throws {
        let manager = LayoutManager()
        manager.replaceLayouts(with: [
            LayoutJSON(
                name: "One",
                windows: [
                    SavedWindow(
                        frame: NSRect(x: 1, y: 2, width: 300, height: 200),
                        source: SavedSource(title: "T", bundleID: "b", windowID: 3))
                ])
        ])
        let before = manager.layouts

        XCTAssertNil(manager.importJSON(manager.exportJSON()))

        XCTAssertEqual(manager.layouts.map(\.windows), before.map(\.windows))
        XCTAssertEqual(manager.layouts.map(\.id), before.map(\.id))
    }

    func testOneLayoutCanBeEditedAsJSON() throws {
        let manager = LayoutManager()
        let first = try XCTUnwrap(manager.createLayout(name: "First"))
        _ = manager.createLayout(name: "Second")
        let text = try XCTUnwrap(manager.exportJSON(id: first.id))

        XCTAssertNil(
            manager.importJSON(
                text.replacingOccurrences(of: "First", with: "Renamed"), into: first.id))

        XCTAssertEqual(manager.layouts.map(\.name), ["Renamed", "Second"])
        XCTAssertEqual(manager.layouts.first?.id, first.id, "it keeps its identity")
    }

    /// Issue #351: layout names are unique.
    func testOneLayoutCannotTakeAnotherLayoutsName() throws {
        let manager = LayoutManager()
        let first = try XCTUnwrap(manager.createLayout(name: "First"))
        _ = manager.createLayout(name: "Second")

        XCTAssertNotNil(
            manager.importJSON(#"{"name":"second","windows":[]}"#, into: first.id))
        XCTAssertNotNil(manager.importJSON(#"{"name":"","windows":[]}"#, into: first.id))
        XCTAssertNotNil(manager.importJSON("[", into: first.id))

        XCTAssertEqual(manager.layouts.map(\.name), ["First", "Second"])
    }

    func testBadTextLeavesLayoutsAlone() {
        let manager = LayoutManager()
        _ = manager.createLayout(name: "Keep")

        XCTAssertNotNil(manager.importJSON("{"))
        XCTAssertNotNil(manager.importJSON(#"[{"name":"","windows":[]}]"#))

        XCTAssertEqual(manager.layouts.map(\.name), ["Keep"])
    }
}

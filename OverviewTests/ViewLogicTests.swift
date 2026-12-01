import Defaults
import SwiftUI
import XCTest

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

    func testBadTextLeavesLayoutsAlone() {
        let manager = LayoutManager()
        _ = manager.createLayout(name: "Keep")

        XCTAssertNotNil(manager.importJSON("{"))
        XCTAssertNotNil(manager.importJSON(#"[{"name":"","windows":[]}]"#))

        XCTAssertEqual(manager.layouts.map(\.name), ["Keep"])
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
                text: .constant("[]"), error: "Example problem", onCancel: {}, onSave: {}),
            named: "json-editor", size: size)
    }
}

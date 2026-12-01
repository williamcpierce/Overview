import Defaults
import XCTest

@MainActor
final class LayoutTests: OverviewTestCase {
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

    func testDeletingTheLaunchLayoutClearsIt() throws {
        let manager = LayoutManager()
        let layout = try XCTUnwrap(manager.createLayout(name: "Launch"))
        Defaults[.launchLayoutUUID] = layout.id
        XCTAssertTrue(manager.shouldApplyLayoutOnLaunch())

        manager.deleteLayout(id: layout.id)
        XCTAssertNil(Defaults[.launchLayoutUUID])
        XCTAssertFalse(manager.shouldApplyLayoutOnLaunch())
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
        let windows = try JSONDecoder().decode([Window].self, from: stored)
        XCTAssertEqual(windows.map(\.frame), [NSRect(x: 10, y: 20, width: 288, height: 162)])
    }
}

import SwiftUI
import XCTest

/// Issue #207.
@MainActor
final class MinimumSizeTests: XCTestCase {
    private func size(_ ratio: CGFloat) -> CGSize {
        PreviewView.minimumSize(lockedAspectRatio: ratio)
    }

    func testUnlockedAndTwoToOne() {
        XCTAssertEqual(size(0), CGSize(width: 100, height: 50))
        XCTAssertEqual(size(2), CGSize(width: 100, height: 50))
    }

    func testBothLimitsKeepTheLockedShape() {
        XCTAssertEqual(size(4), CGSize(width: 200, height: 50))
        XCTAssertEqual(size(0.5), CGSize(width: 100, height: 200))
    }
}

/// Issue #193.
final class SourceListingTests: XCTestCase {
    private struct Window: FilterableWindow {
        let title: String?
        let applicationName: String?
        var frame = CGRect.zero
        var windowLayer = 0
        var bundleIdentifier: String?
    }

    private let windows = [
        Window(title: "Zebra", applicationName: "Alpha"),
        Window(title: "Apple", applicationName: "Beta"),
        Window(title: "Mango", applicationName: "Alpha"),
    ]

    private func listing(grouped: Bool) -> [(String?, [String?])] {
        SourceListing.sections(windows, groupedByApplication: grouped)
            .map { ($0.application, $0.sources.map(\.title)) }
    }

    func testGroupedByApplication() {
        let sections = listing(grouped: true)
        XCTAssertEqual(sections.map(\.0), ["Alpha", "Beta"])
        XCTAssertEqual(sections.map(\.1), [["Mango", "Zebra"], ["Apple"]])
    }

    func testOneListByTitle() {
        let sections = listing(grouped: false)
        XCTAssertEqual(sections.map(\.0), [nil])
        XCTAssertEqual(sections.map(\.1), [["Apple", "Mango", "Zebra"]])
        XCTAssertTrue(
            SourceListing.sections([Window](), groupedByApplication: false).isEmpty)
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

/// The menu bar icon shows whether previews are hidden or being edited.
final class MenuBarIconTests: XCTestCase {
    private func symbol(_ hidingAll: Bool, _ editing: Bool) -> String {
        PreviewManager.menuBarSymbol(hidingAll: hidingAll, editing: editing)
    }

    func testEachStateHasItsOwnIcon() {
        XCTAssertEqual(symbol(false, false), "square.2.layers.3d.top.filled")
        XCTAssertEqual(symbol(true, false), "square.2.layers.3d")
        XCTAssertEqual(symbol(false, true), "square.3.layers.3d.middle.filled")
        XCTAssertEqual(symbol(true, true), "square.3.layers.3d")
    }
}

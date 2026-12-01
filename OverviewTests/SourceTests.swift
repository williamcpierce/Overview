import SwiftUI
import XCTest

private struct FakeWindow: FilterableWindow {
    var title: String? = "Window"
    var frame = CGRect(x: 0, y: 0, width: 800, height: 600)
    var windowLayer = 0
    var bundleIdentifier: String? = "com.example.game"
    var applicationName: String? = "Game"
}

final class SourceFilterTests: XCTestCase {
    private func filtered(
        _ windows: [FakeWindow], names: [String] = [], blocklist: Bool = true
    ) -> [FakeWindow] {
        SourceFilterService().filterSources(
            windows, appFilterNames: names, isFilterBlocklist: blocklist)
    }

    func testOrdinaryWindowsAreOffered() {
        XCTAssertEqual(filtered([FakeWindow()]).count, 1)
    }

    func testUnsuitableWindowsAreHidden() {
        let windows = [
            FakeWindow(title: nil),
            FakeWindow(title: ""),
            FakeWindow(frame: CGRect(x: 0, y: 0, width: 800, height: 100)),
            FakeWindow(windowLayer: 25),
            FakeWindow(bundleIdentifier: Bundle.main.bundleIdentifier),
            FakeWindow(bundleIdentifier: "com.apple.controlcenter"),
            FakeWindow(bundleIdentifier: "com.apple.systemuiserver"),
            FakeWindow(title: "Desktop", bundleIdentifier: "com.apple.finder"),
        ]
        XCTAssertTrue(filtered(windows).isEmpty)
    }

    func testBlocklistAndAllowlist() {
        let windows = [FakeWindow(), FakeWindow(applicationName: "Notes")]
        XCTAssertEqual(filtered(windows, names: ["Notes"]).map(\.applicationName), ["Game"])
        XCTAssertEqual(
            filtered(windows, names: ["Notes"], blocklist: false).map(\.applicationName), ["Notes"])
        XCTAssertTrue(filtered(windows, blocklist: false).isEmpty)
    }
}

/// Issue #184.
final class SourceTitleFilterTests: XCTestCase {
    private func titles(apps: [String] = [], terms: [String], blocklist: Bool) -> [String] {
        let windows = [
            FakeWindow(title: "EVE - Pilot One"),
            FakeWindow(title: "Inbox", applicationName: "Mail"),
        ]
        return SourceFilterService().filterSources(
            windows, appFilterNames: apps, isFilterBlocklist: blocklist, titleTerms: terms
        ).compactMap(\.title)
    }

    func testBlocklistHidesMatchingTitlesIgnoringCase() {
        XCTAssertEqual(titles(terms: ["eve -"], blocklist: true), ["Inbox"])
        XCTAssertEqual(titles(terms: [], blocklist: true).count, 2)
    }

    func testAllowlistKeepsMatchingTitlesOrApplications() {
        XCTAssertEqual(titles(terms: ["eve -"], blocklist: false), ["EVE - Pilot One"])
        XCTAssertEqual(titles(apps: ["Mail"], terms: ["pilot"], blocklist: false).count, 2)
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

/// PR #424: finding a saved window again. Issues #405, #149 and #12.
final class SavedSourceTests: XCTestCase {
    private struct Live: IdentifiableWindow {
        let windowID: CGWindowID
        let title: String?
        let bundleIdentifier: String?
    }

    private let saved = SavedSource(title: "EVE - One", bundleID: "eve", windowID: 7)

    private func found(_ windows: [Live]) -> CGWindowID? {
        saved.match(in: windows)?.windowID
    }

    func testPrefersTheSameWindowThenItsTitleThenItsID() {
        let sameTitle = Live(windowID: 1, title: "EVE - One", bundleIdentifier: "eve")
        let retitled = Live(windowID: 7, title: "EVE - Other", bundleIdentifier: "eve")
        let exact = Live(windowID: 7, title: "EVE - One", bundleIdentifier: "eve")

        XCTAssertEqual(found([sameTitle, retitled, exact]), 7)
        XCTAssertEqual(found([sameTitle]), 1)
        XCTAssertEqual(saved.match(in: [retitled])?.title, "EVE - Other")
    }

    /// After a restart, another client can be given the saved window's ID.
    func testTheTitleWinsOverAReusedWindowID() {
        let reused = Live(windowID: 7, title: "EVE - Two", bundleIdentifier: "eve")
        let character = Live(windowID: 3, title: "EVE - One", bundleIdentifier: "eve")

        XCTAssertEqual(found([reused, character]), 3)
    }

    /// One unreadable source would otherwise hide every saved layout.
    func testASourceWithMissingFieldsStillLoads() throws {
        let stored = Data(#"[{"x":1,"y":2,"width":3,"height":4,"source":{"windowID":7}}]"#.utf8)
        let source = try XCTUnwrap(
            JSONDecoder().decode([SavedWindow].self, from: stored).first?.source)

        XCTAssertEqual(source, SavedSource(title: "", bundleID: nil, windowID: 7))
        XCTAssertEqual(
            source.match(in: [Live(windowID: 7, title: "Any", bundleIdentifier: nil)])?.windowID, 7)
        XCTAssertNil(
            SavedSource(title: "", bundleID: nil, windowID: nil)
                .match(in: [Live(windowID: 7, title: "", bundleIdentifier: nil)]))
    }

    func testNeverTakesAWindowFromAnotherApplication() {
        XCTAssertNil(found([Live(windowID: 7, title: "EVE - One", bundleIdentifier: "browser")]))
        XCTAssertNil(found([]))
    }

    /// Capture recovery keeps the same window while it exists, and otherwise
    /// follows a window that replaced it. PR #409 by @madejusz.
    func testRecoveryFollowsTheSameWindowThenAReplacement() {
        let current = Live(windowID: 7, title: "EVE - One", bundleIdentifier: "eve")
        let retitled = Live(windowID: 7, title: "EVE", bundleIdentifier: "eve")
        let recreated = Live(windowID: 9, title: "EVE - One", bundleIdentifier: "eve")
        let elsewhere = Live(windowID: 4, title: "EVE - One", bundleIdentifier: "browser")

        func replacement(_ windows: [Live]) -> CGWindowID? {
            CaptureCoordinator.replacement(for: current, in: windows)?.windowID
        }
        XCTAssertEqual(replacement([recreated, retitled]), 7)
        XCTAssertEqual(replacement([elsewhere, recreated]), 9)
        XCTAssertNil(replacement([elsewhere]))
    }

    func testUntitledWindowsAreNotSaved() {
        XCTAssertNil(SavedSource(Live(windowID: 1, title: "", bundleIdentifier: "a")))
    }

    func testOlderStoredWindowsHaveNoSource() throws {
        let stored = Data(#"[{"x":1,"y":2,"width":3,"height":4}]"#.utf8)
        XCTAssertNil(try JSONDecoder().decode([SavedWindow].self, from: stored).first?.source)
    }
}

/// The window list is checked once a second, and a check can take longer than
/// that. The next tick is then skipped rather than started alongside.
@MainActor
final class SourceObserverTests: OverviewTestCase {
    func testASlowCheckIsNotDoubledUp() async throws {
        let observer = SourceObserverService()
        let id = UUID()
        var started = 0
        observer.addObserver(
            id: id, onFocusChanged: {},
            onTitleChanged: {
                started += 1
                try? await Task.sleep(nanoseconds: 2_500_000_000)
            })
        defer { observer.removeObserver(id: id) }

        try await waitUntil("the first check starts", timeout: 3) { started == 1 }
        // Ticks come at one and two seconds from now, while the check still runs.
        try await Task.sleep(nanoseconds: 1_800_000_000)

        XCTAssertEqual(started, 1)
    }
}

import Defaults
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

    /// Issue #197: only saved filter entries narrow the list, so an empty blocklist offers
    /// every suitable window and an unsaved entry cannot hide any.
    func testAnEmptyBlocklistOffersEveryWindow() {
        let windows = [FakeWindow(), FakeWindow(applicationName: "Notes")]
        XCTAssertEqual(filtered(windows, names: []).count, 2)
        XCTAssertEqual(filtered(windows, names: ["  "]).count, 2, "a blank entry matches nothing")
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

/// The window list is checked at the title polling rate, and a check can take longer
/// than that. The next tick is then skipped rather than started alongside.
@MainActor
final class SourceObserverTests: OverviewTestCase {
    /// Issues #310 and #326: overlapping window-list checks.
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
        // Ticks come every half second, while the check still runs.
        try await Task.sleep(nanoseconds: 1_600_000_000)

        XCTAssertEqual(started, 1)
    }

    /// Issue #59: titles are checked repeatedly, so a renamed window is noticed.
    func testTitlesAreCheckedRepeatedly() async throws {
        let observer = SourceObserverService()
        let id = UUID()
        var checks = 0
        observer.addObserver(id: id, onFocusChanged: {}, onTitleChanged: { checks += 1 })
        try await waitUntil("several checks", timeout: 5) { checks >= 3 }

        observer.removeObserver(id: id)
        try await Task.sleep(nanoseconds: 600_000_000)
        let after = checks
        try await Task.sleep(nanoseconds: 1_100_000_000)
        XCTAssertEqual(checks, after, "a removed observer is not called again")
    }

    /// A new rate applies at once: at 1 Hz, five more checks in a second and a half
    /// could not happen.
    func testChangingTheRateChangesHowOftenTitlesAreChecked() async throws {
        Defaults[.titlePollingRate] = 1
        defer { Defaults[.titlePollingRate] = TitlePolling.defaultRate }
        let observer = SourceObserverService()
        let id = UUID()
        var checks = 0
        observer.addObserver(id: id, onFocusChanged: {}, onTitleChanged: { checks += 1 })
        defer { observer.removeObserver(id: id) }

        try await waitUntil("the first check", timeout: 3) { checks >= 1 }
        let before = checks
        Defaults[.titlePollingRate] = 10
        try await waitUntil("five more checks, sooner than at 1 Hz", timeout: 1.5) {
            checks >= before + 5
        }
    }

    /// Issue #306: any application becoming active, including another window of the
    /// application already in front, tells observers that focus may have changed.
    func testFocusObserversAreToldWhenAnApplicationBecomesActive() async throws {
        let observer = SourceObserverService()
        let id = UUID()
        var told = 0
        observer.addObserver(id: id, onFocusChanged: { told += 1 }, onTitleChanged: {})
        defer { observer.removeObserver(id: id) }

        for _ in 0..<2 {
            NSWorkspace.shared.notificationCenter.post(
                name: NSWorkspace.didActivateApplicationNotification, object: nil)
        }
        try await waitUntil("both activations", timeout: 3) { told >= 2 }

        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: nil)
        try await waitUntil("a window becoming key", timeout: 3) { told >= 3 }
    }
}

final class TitlePollingTests: XCTestCase {
    func testTheIntervalFollowsTheRate() {
        XCTAssertEqual(TitlePolling.interval(forRate: 2), 0.5)
        XCTAssertEqual(TitlePolling.interval(forRate: 1), 1)
        XCTAssertEqual(TitlePolling.interval(forRate: 10), 0.1)
    }

    /// A stored value outside the slider, from an edited file, is kept in range.
    func testARateOutsideTheRangeIsKeptInIt() {
        XCTAssertEqual(TitlePolling.interval(forRate: 0), 1)
        XCTAssertEqual(TitlePolling.interval(forRate: -3), 1)
        XCTAssertEqual(TitlePolling.interval(forRate: 500), 0.1)
    }

    func testTheRateIsShownInHertz() {
        XCTAssertEqual(CaptureSettingsSection.rateText(2), "2 Hz")
        XCTAssertEqual(CaptureSettingsSection.rateText(10), "10 Hz")
    }
}

final class WindowCensusTests: XCTestCase {
    private func info(
        pid: Int, number: Int, name: String?, x: Int = 0, width: Int = 800
    ) -> [CFString: Any] {
        var window: [CFString: Any] = [
            kCGWindowOwnerPID: pid,
            kCGWindowNumber: number,
            kCGWindowBounds: ["X": x, "Y": 10, "Width": width, "Height": 600],
        ]
        window[kCGWindowName] = name
        return window
    }

    func testReadsTitlesAndSizesFromTheWindowServer() {
        let census = WindowCensus(windowInfo: [info(pid: 7, number: 3, name: "Notes", width: 500)])
        let id = WindowCensus.WindowID(processID: 7, windowID: 3)

        XCTAssertEqual(census.titles, [id: "Notes"])
        XCTAssertEqual(census.sizes, [id: CGSize(width: 500, height: 600)])
    }

    func testAWindowWithoutATitleHasNoTitleButHasASize() {
        let census = WindowCensus(
            windowInfo: [info(pid: 1, number: 1, name: nil), info(pid: 1, number: 2, name: "")])

        XCTAssertTrue(census.titles.isEmpty)
        XCTAssertEqual(census.sizes.count, 2)
    }

    func testIncompleteDescriptionsAreSkipped() {
        let census = WindowCensus(windowInfo: [[kCGWindowName: "No number"]])
        XCTAssertTrue(census.entries.isEmpty)
    }

    func testMovingAWindowChangesTheCensusButNotItsSize() {
        let before = WindowCensus(windowInfo: [info(pid: 1, number: 1, name: "A", x: 0)])
        let after = WindowCensus(windowInfo: [info(pid: 1, number: 1, name: "A", x: 40)])

        XCTAssertNotEqual(before, after)
        XCTAssertEqual(before.sizes, after.sizes)
    }

    func testTheCurrentCensusListsWindows() {
        _ = NSApplication.shared
        XCTAssertFalse(WindowCensus.current().entries.isEmpty)
    }
}

/// ScreenCaptureKit's window list is slow and grows with every window on the system,
/// so it is read when a window has changed, and shared by whoever asks meanwhile.
@MainActor
final class SourceSnapshotTests: OverviewTestCase {
    private var census = WindowCensus()
    private var listings = 0

    private func entry(_ title: String) -> WindowCensus.Entry {
        WindowCensus.Entry(title: title, frame: CGRect(x: 0, y: 0, width: 800, height: 600))
    }

    private func makeSources(listing: @escaping () async -> Void = {}) async throws
        -> SourceManager
    {
        let permission = PermissionManager(accessCheck: {})
        try await permission.ensurePermission()
        return SourceManager(
            permissionManager: permission,
            listWindows: { [unowned self] in
                listings += 1
                await listing()
                return []
            },
            census: { [unowned self] in census })
    }

    func testAnUnchangedCensusListsWindowsOnce() async throws {
        let sources = try await makeSources()
        census = WindowCensus(entries: [.init(processID: 1, windowID: 1): entry("A")])

        _ = try await sources.filteredSources()
        _ = try await sources.filteredSources()

        XCTAssertEqual(listings, 1)
    }

    func testAChangedWindowListsWindowsAgain() async throws {
        let sources = try await makeSources()
        census = WindowCensus(entries: [.init(processID: 1, windowID: 1): entry("A")])
        _ = try await sources.filteredSources()

        census = WindowCensus(entries: [.init(processID: 1, windowID: 1): entry("Renamed")])
        _ = try await sources.filteredSources()

        XCTAssertEqual(listings, 2)
    }

    func testRequestsMadeTogetherShareOneListing() async throws {
        let sources = try await makeSources(listing: {
            try? await Task.sleep(nanoseconds: 200_000_000)
        })
        census = WindowCensus(entries: [.init(processID: 1, windowID: 1): entry("A")])

        async let first = sources.filteredSources()
        async let second = sources.filteredSources()
        async let third = sources.filteredSources()
        _ = try await (first, second, third)

        XCTAssertEqual(listings, 1)
    }

    func testChecksOfTitlesDoNotListWindows() async throws {
        let sources = try await makeSources()
        let id = WindowCensus.WindowID(processID: 1, windowID: 1)
        census = WindowCensus(entries: [id: entry("A")])

        await sources.updateSourceTitles()
        XCTAssertEqual(sources.sourceTitles, [id: "A"])
        XCTAssertEqual(sources.sourceSizes, [id: CGSize(width: 800, height: 600)])

        census = WindowCensus(entries: [id: entry("B")])
        await sources.updateSourceTitles()
        XCTAssertEqual(sources.sourceTitles, [id: "B"])
        XCTAssertEqual(listings, 0)
    }
}

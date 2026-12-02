import Defaults
import ScreenCaptureKit
import SwiftUI
import XCTest

final class LayoutFollowingTests: XCTestCase {
    private struct Live: IdentifiableWindow {
        let windowID: CGWindowID
        let title: String?
        var bundleIdentifier: String? = "game"
    }

    private typealias Entry = LayoutFollowing.Entry

    private let frame = NSRect(x: 10, y: 20, width: 300, height: 200)

    private func layout(_ titles: [String], opens: Bool = true) -> Layout {
        Layout(
            name: "Clients",
            windows: titles.map {
                SavedWindow(
                    frame: frame, source: SavedSource(title: $0, bundleID: "game", windowID: nil))
            },
            opensWithWindows: opens)
    }

    private func opened(
        _ layouts: [Layout], _ windows: [Live], showing: Set<Entry> = [],
        previewed: Set<CGWindowID> = [], lastOpened: [Entry: CGWindowID] = [:]
    ) -> [CGWindowID] {
        LayoutFollowing.openings(
            layouts: layouts, windows: windows, showing: showing, previewed: previewed,
            lastOpened: lastOpened
        ).map(\.window.windowID)
    }

    func testAWindowInTheLayoutGetsItsPreview() {
        let clients = layout(["One", "Two"])

        let openings = LayoutFollowing.openings(
            layouts: [clients], windows: [Live(windowID: 5, title: "Two")], showing: [],
            previewed: [], lastOpened: [:])

        XCTAssertEqual(openings.map(\.window.windowID), [5])
        XCTAssertEqual(openings.first?.entry, Entry(layoutID: clients.id, index: 1))
        XCTAssertEqual(openings.first?.saved.frame, frame)
    }

    func testOnlyLayoutsThatOpenWithTheirWindows() {
        XCTAssertEqual(
            opened([layout(["One"], opens: false)], [Live(windowID: 1, title: "One")]), [])
    }

    func testOtherWindowsAreLeftAlone() {
        XCTAssertEqual(opened([layout(["One"])], [Live(windowID: 1, title: "Other")]), [])
        XCTAssertEqual(
            opened(
                [layout(["One"])], [Live(windowID: 1, title: "One", bundleIdentifier: "browser")]),
            [])
    }

    func testAnEntryThatIsShowingIsLeftAlone() {
        let clients = layout(["One"])
        let entry = Entry(layoutID: clients.id, index: 0)

        XCTAssertEqual(opened([clients], [Live(windowID: 1, title: "One")], showing: [entry]), [])
    }

    /// For example a preview restored on launch, or opened by hand.
    func testAWindowAnotherPreviewShowsIsLeftAlone() {
        XCTAssertEqual(
            opened([layout(["One"])], [Live(windowID: 1, title: "One")], previewed: [1]), [])
    }

    func testAPreviewTheUserClosedIsNotOpenedAgainForTheSameWindow() {
        let clients = layout(["One"])
        let entry = Entry(layoutID: clients.id, index: 0)

        XCTAssertEqual(
            opened([clients], [Live(windowID: 1, title: "One")], lastOpened: [entry: 1]), [])
        XCTAssertEqual(
            opened([clients], [Live(windowID: 2, title: "One")], lastOpened: [entry: 1]), [2],
            "the window came back")
    }

    /// Game clients that have not logged in share one title.
    func testEntriesWithTheSameTitleEachGetTheirOwnWindow() {
        let windows = [Live(windowID: 1, title: "EVE"), Live(windowID: 2, title: "EVE")]

        XCTAssertEqual(opened([layout(["EVE", "EVE"])], windows), [1, 2])
        XCTAssertEqual(opened([layout(["EVE", "EVE", "EVE"])], windows), [1, 2])
    }

    func testAnEntryWithoutASourceIsSkipped() {
        let blank = Layout(
            name: "Blank", windows: [SavedWindow(frame: frame)], opensWithWindows: true)

        XCTAssertEqual(opened([blank], [Live(windowID: 1, title: "One")]), [])
    }
}

final class LayoutOpensWithWindowsStorageTests: OverviewTestCase {
    /// Layouts saved before the setting existed must still load.
    func testEarlierLayoutsStillLoad() throws {
        let earlier = Data(
            #"[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Old","windows":[],"createdAt":0,"updatedAt":0}]"#
                .utf8)

        let layouts = try JSONDecoder().decode([Layout].self, from: earlier)

        XCTAssertEqual(layouts.map(\.name), ["Old"])
        XCTAssertEqual(layouts.first?.opensWithWindows, false)
    }

    func testEarlierJSONStillImports() {
        let manager = LayoutManager()

        XCTAssertNil(manager.importJSON(#"[{"name":"Old","windows":[]}]"#))
        XCTAssertEqual(manager.layouts.first?.opensWithWindows, false)
    }

    func testTheSettingIsInTheJSONAndKeptThroughIt() throws {
        let manager = LayoutManager()
        let layout = try XCTUnwrap(manager.createLayout(name: "Clients"))
        manager.setOpensWithWindows(id: layout.id, true)

        XCTAssertTrue(manager.exportJSON().contains(#""opensWithWindows" : true"#))
        XCTAssertNil(manager.importJSON(manager.exportJSON()))
        XCTAssertEqual(manager.layouts.first?.opensWithWindows, true)
        XCTAssertEqual(manager.layouts.first?.id, layout.id)
    }

    func testTheSettingIsSaved() throws {
        let manager = LayoutManager()
        let layout = try XCTUnwrap(manager.createLayout(name: "Clients"))
        manager.setOpensWithWindows(id: layout.id, true)

        XCTAssertEqual(LayoutManager().layouts.first?.opensWithWindows, true)
    }

    func testTheSummarySaysSo() {
        var layout = Layout(name: "Clients", windows: [SavedWindow(frame: .zero)])
        XCTAssertEqual(LayoutSettingsTab.summary(of: layout), "1 window")

        layout.opensWithWindows = true
        XCTAssertEqual(LayoutSettingsTab.summary(of: layout), "1 window · opens with its windows")
    }
}

/// The whole feature against windows the tests open and destroy.
@MainActor
final class LayoutFollowingLiveTests: LivePreviewTestCase {
    /// Unique to each test, since closed windows go on being listed for a while.
    private var prefix = ""
    private let place = NSRect(x: 640, y: 480, width: 330, height: 190)

    override func setUp() async throws {
        try await super.setUp()
        prefix = "Client \(UUID().uuidString.prefix(8))"
        Defaults[.createOnLaunch] = false
        manager.handleWindowsOnLaunch()
    }

    override func tearDown() async throws {
        // The test case lives until the suite ends; a kept layout would follow the
        // next test's windows.
        layouts?.resetToDefaults()
        try await super.tearDown()
    }

    private func title(_ name: String) -> String { "\(prefix) \(name)" }

    /// How a layout remembers the window, read from the window list. Showing it
    /// would need a capture, and that is not what is being tested.
    private func savedSource(of name: String) async throws -> SavedSource {
        // The test case skips itself before macOS 14.4.
        guard #available(macOS 14.4, *) else { throw XCTSkip("Needs macOS 14.4") }
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            let windows = try await SCShareableContent.currentProcess.windows
            if let window = windows.first(where: { $0.title == title(name) }),
                let source = SavedSource(window)
            {
                return source
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        throw XCTSkip("\(title(name)) was never listed")
    }

    /// A layout of these windows, all at `place`, that opens with them.
    @discardableResult
    private func followingLayout(of names: [String], opens: Bool = true) async throws -> Layout {
        var windows: [SavedWindow] = []
        for name in names {
            windows.append(SavedWindow(frame: place, source: try await savedSource(of: name)))
        }
        layouts.replaceLayouts(with: [LayoutJSON(name: prefix, windows: windows)])
        let layout = try XCTUnwrap(layouts.layouts.first)
        if opens { layouts.setOpensWithWindows(id: layout.id, true) }
        return layout
    }

    private func closeAllPreviews() async throws {
        Defaults[.closeWindowsOnApply] = true
        manager.applyLayout(Layout(name: "empty", windows: []))
        try await waitUntil("previews close") { manager.captureCoordinators.isEmpty }
    }

    private func waitForPreviews(_ count: Int, timeout: TimeInterval = 10) async throws {
        try await waitUntil("\(count) previews are capturing", timeout: timeout) {
            manager.captureCoordinators.filter(\.isCapturing).count == count
                && manager.captureCoordinators.count == count
        }
    }

    private var previewWindows: [NSWindow] {
        NSApp.windows.filter {
            $0.contentView?.ancestorOrSelf(ofType: NSHostingView<PreviewView>.self) != nil
                && $0.isVisible
        }
    }

    func testAWindowThatAppearsGetsItsPreviewWhereTheLayoutHasIt() async throws {
        var first: NSWindow? = openTarget(title("One"))
        let layout = try await followingLayout(of: ["One"], opens: false)
        destroy(&first)
        // macOS goes on reporting a closed window for a moment.
        try await Task.sleep(nanoseconds: 1_000_000_000)
        layouts.setOpensWithWindows(id: layout.id, true)
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertTrue(manager.captureCoordinators.isEmpty, "nothing to open yet")

        _ = openTarget(title("One"))

        try await waitForPreviews(1)
        XCTAssertEqual(previewWindows.map(\.frame), [place])
        XCTAssertEqual(manager.captureCoordinators.first?.sourceWindowTitle, title("One"))
    }

    func testWindowsAlreadyOpenGetTheirPreviewsWhenSwitchedOn() async throws {
        _ = openTarget(title("One"))

        try await followingLayout(of: ["One"])

        try await waitForPreviews(1)
    }

    func testNothingOpensWhenTheLayoutIsOff() async throws {
        _ = openTarget(title("One"))
        let layout = try await followingLayout(of: ["One"])
        try await waitForPreviews(1)
        layouts.setOpensWithWindows(id: layout.id, false)
        try await closeAllPreviews()

        _ = openTarget(title("Two"))
        try await Task.sleep(nanoseconds: 1_500_000_000)

        XCTAssertTrue(manager.captureCoordinators.isEmpty)
    }

    func testWithCloseOnCaptureStopThePreviewClosesWithItsWindowAndReturns() async throws {
        Defaults[.closeOnCaptureStop] = true
        var client: NSWindow? = openTarget(title("One"))
        try await followingLayout(of: ["One"])
        try await waitForPreviews(1)

        destroy(&client)
        try await waitUntil("the preview closes", timeout: 20) {
            manager.captureCoordinators.isEmpty
        }

        _ = openTarget(title("One"))
        try await waitForPreviews(1)
    }

    /// Without it, the preview waits on the source list, and is used again.
    func testWithoutCloseOnCaptureStopTheWaitingPreviewIsUsedAgain() async throws {
        Defaults[.closeOnCaptureStop] = false
        var client: NSWindow? = openTarget(title("One"))
        try await followingLayout(of: ["One"])
        try await waitForPreviews(1)
        let preview = try XCTUnwrap(previewWindows.first)

        destroy(&client)
        try await waitUntil("the capture stops", timeout: 20) {
            manager.captureCoordinators.allSatisfy { !$0.isCapturing }
        }
        _ = openTarget(title("One"))

        try await waitForPreviews(1)
        XCTAssertEqual(previewWindows, [preview])
    }

    func testAPreviewTheUserClosedStaysClosed() async throws {
        _ = openTarget(title("One"))
        try await followingLayout(of: ["One"])
        try await waitForPreviews(1)

        manager.closeWindow(try XCTUnwrap(previewWindows.first))
        try await waitUntil("it closes") { manager.captureCoordinators.isEmpty }
        manager.followLayouts()
        try await Task.sleep(nanoseconds: 1_500_000_000)

        XCTAssertTrue(manager.captureCoordinators.isEmpty)
    }

    func testEachWindowGetsOnePreview() async throws {
        _ = openTarget(title("One"), color: .red)
        _ = openTarget(title("Two"), color: .blue)

        try await followingLayout(of: ["One", "Two"])

        try await waitForPreviews(2)
        try await Task.sleep(nanoseconds: 1_500_000_000)
        XCTAssertEqual(manager.captureCoordinators.count, 2, "none opened twice")
    }

    /// A preview restored on launch, or opened by hand, is not doubled.
    func testAWindowAlreadyShownGetsNoSecondPreview() async throws {
        _ = openTarget(title("One"))
        _ = try await startShowing(title("One"), at: place)
        let layout = try await followingLayout(of: ["One"], opens: false)

        layouts.setOpensWithWindows(id: layout.id, true)
        try await Task.sleep(nanoseconds: 1_500_000_000)

        XCTAssertEqual(manager.captureCoordinators.count, 1)
    }
}

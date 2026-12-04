import AppKit
import XCTest

/// Finding a source window's Accessibility element, issues #6 and #322.
final class AccessibilityWindowMatchTests: XCTestCase {
    private typealias Candidate = AccessibilityWindowMatch.Candidate

    private let frame = CGRect(x: 0, y: 25, width: 1280, height: 720)

    private func match(
        _ windowID: CGWindowID, title: String? = "EVE - Pilot", frame: CGRect? = nil,
        in candidates: [Candidate]
    ) -> Int? {
        AccessibilityWindowMatch(windowID: windowID, title: title, frame: frame)
            .index(in: candidates)
    }

    func testTheSameWindowNumberWins() {
        let candidates = [
            Candidate(windowID: 1, title: "EVE - Pilot", frame: frame),
            Candidate(windowID: 2, title: "Other", frame: nil),
        ]
        XCTAssertEqual(match(2, in: candidates), 1, "the number wins over the title")
    }

    func testAWindowWithAnotherNumberIsNeverTaken() {
        let candidates = [Candidate(windowID: 1, title: "EVE - Pilot", frame: frame)]
        XCTAssertNil(match(2, frame: frame, in: candidates))
    }

    func testWithoutNumbersTheTitleAndFrameDecide() {
        let elsewhere = frame.offsetBy(dx: 1300, dy: 0)
        let candidates = [
            Candidate(windowID: nil, title: "EVE - Pilot", frame: elsewhere),
            Candidate(windowID: nil, title: "EVE - Pilot", frame: frame.offsetBy(dx: 1, dy: 0)),
        ]
        XCTAssertEqual(match(9, frame: frame, in: candidates), 1, "rounding is allowed for")
        XCTAssertEqual(
            match(9, in: [Candidate(windowID: nil, title: "EVE - Pilot", frame: nil)]), 0,
            "a title alone is enough when it is the only one")
    }

    /// Two clients before logging in have the same title.
    func testLookalikeWindowsAreNotGuessedBetween() {
        let candidates = [
            Candidate(windowID: nil, title: "EVE", frame: frame),
            Candidate(windowID: nil, title: "EVE", frame: frame),
        ]
        XCTAssertNil(match(9, title: "EVE", frame: frame, in: candidates))
        XCTAssertNil(match(9, title: "EVE", in: candidates))
        XCTAssertNil(match(9, title: nil, in: [Candidate(windowID: nil, title: nil, frame: nil)]))
    }
}

final class WindowFocusTests: XCTestCase {
    private func isFocused(
        _ processID: pid_t?, _ windowID: CGWindowID?, focused: (pid_t?, CGWindowID?)
    ) -> Bool {
        CaptureCoordinator.isFocused(
            processID: processID, windowID: windowID, focusedProcessID: focused.0,
            focusedWindowID: focused.1)
    }

    /// Issue #306: with the window in use known, only its preview is focused.
    func testTheExactWindowIsFocusedWhenItIsKnown() {
        XCTAssertTrue(isFocused(1, 10, focused: (1, 10)))
        XCTAssertFalse(isFocused(1, 11, focused: (1, 10)), "another window of the application")
        XCTAssertFalse(isFocused(2, 10, focused: (1, 10)))
    }

    func testEveryWindowOfTheApplicationIsFocusedWhenOnlyItIsKnown() {
        XCTAssertTrue(isFocused(1, 10, focused: (1, nil)))
        XCTAssertTrue(isFocused(1, 11, focused: (1, nil)))
        XCTAssertFalse(isFocused(2, 10, focused: (1, nil)))
        XCTAssertFalse(isFocused(nil, nil, focused: (nil, nil)))
    }

    /// The private calls that switch to a window on another desktop, such as a
    /// full screen one. If a macOS release removes them, switching falls back to
    /// activating the application, and this says so.
    func testTheCallsToSwitchDesktopsExist() {
        XCTAssertTrue(SkyLightFocus.isAvailable)
    }

    /// The private call that reaches a window on another desktop, which an
    /// application does not list. Without it, such a window can be switched to
    /// but not minimized, closed or taken out of full screen.
    func testTheCallToReachOtherDesktopsExists() {
        XCTAssertTrue(OtherDesktopWindows.isAvailable)
    }

    /// The layout AltTab uses: process, zero, marker, element number.
    func testAnElementTokenHoldsTheProcessAndNumber() {
        let token = OtherDesktopWindows.token(processID: 0x0102_0304, elementNumber: 0x0506)
        XCTAssertEqual(token.count, 20)
        let words = token.withUnsafeBytes { bytes in
            (
                bytes.loadUnaligned(fromByteOffset: 0, as: Int32.self),
                bytes.loadUnaligned(fromByteOffset: 4, as: Int32.self),
                bytes.loadUnaligned(fromByteOffset: 8, as: Int32.self),
                bytes.loadUnaligned(fromByteOffset: 12, as: UInt64.self)
            )
        }
        XCTAssertEqual(words.0, 0x0102_0304)
        XCTAssertEqual(words.1, 0)
        XCTAssertEqual(words.2, 0x636F_636F)
        XCTAssertEqual(words.3, 0x0506)
    }

    /// A window that does not exist is not found, and looking does not hang:
    /// without Accessibility permission, or with an application that does not
    /// answer, the search stops at once.
    func testSearchingForAMissingWindowEndsQuickly() {
        let start = Date()
        XCTAssertNil(
            OtherDesktopWindows.element(
                processID: ProcessInfo.processInfo.processIdentifier, windowID: .max))
        XCTAssertLessThan(
            Date().timeIntervalSince(start), OtherDesktopWindows.searchTimeLimit + 0.5)
    }

    /// Issue #408: the pointer ends where it was.
    func testThePointerIsNudgedAndPutBack() {
        let location = CGPoint(x: 100, y: 200)
        let path = PointerNudge.path(from: location)
        XCTAssertEqual(path.last, location)
        XCTAssertNotEqual(path.first, location)
    }
}

/// Issue #183 and #6: a shortcut's title leads to a window, not only its application.
final class ShortcutWindowTargetTests: XCTestCase {
    private let windows: [[CFString: Any]] = [
        [
            kCGWindowName: "EVE - Pilot", kCGWindowOwnerName: "EVE", kCGWindowOwnerPID: pid_t(7),
            kCGWindowNumber: 70, kCGWindowLayer: 0,
            kCGWindowBounds: CGRect(x: 0, y: 25, width: 800, height: 600)
                .dictionaryRepresentation,
        ],
        [
            kCGWindowName: "", kCGWindowOwnerName: "Notes", kCGWindowOwnerPID: pid_t(8),
            kCGWindowLayer: 0,
        ],
    ]

    func testAWindowTitleGivesThatWindow() throws {
        let target = try XCTUnwrap(SourceFocusService.target(matching: "EVE - Pilot", in: windows))
        XCTAssertEqual(target.processID, 7)
        XCTAssertEqual(target.window?.windowID, 70)
        XCTAssertEqual(target.window?.frame, CGRect(x: 0, y: 25, width: 800, height: 600))
    }

    func testAnApplicationNameLeavesTheWindowToTheApplication() throws {
        let target = try XCTUnwrap(SourceFocusService.target(matching: "Notes", in: windows))
        XCTAssertEqual(target.processID, 8)
        XCTAssertNil(target.window)
    }
}

/// Which window of the application in front is in use.
@MainActor
final class FocusedWindowTests: OverviewTestCase {
    func testTheWindowInUseIsPublishedWithItsApplication() async throws {
        let sources = SourceManager(
            permissionManager: deniedPermissionManager(), mainWindow: { _ in 42 })

        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        try await waitUntil("the focused window is read", timeout: 3) {
            sources.focusedWindowId == 42
        }
        XCTAssertNotNil(sources.focusedProcessId)
    }
}

/// The Source Window menu offers only what the window allows.
final class SourceWindowMenuTests: XCTestCase {
    func testAFullScreenWindowCannotBeMinimized() {
        let menu = SourceWindowMenu(
            state: SourceWindowState(isFullScreen: true), isMinimized: false)

        XCTAssertEqual(menu.minimizeTitle, "Minimize")
        XCTAssertFalse(menu.isMinimizeEnabled)
        XCTAssertEqual(menu.fullScreenTitle, "Exit Full Screen")
        XCTAssertTrue(menu.isFullScreenEnabled)
        XCTAssertTrue(menu.isCloseEnabled)
    }

    func testAWindowedWindowCanBeMinimized() {
        let menu = SourceWindowMenu(state: SourceWindowState(), isMinimized: false)

        XCTAssertTrue(menu.isMinimizeEnabled)
        XCTAssertEqual(menu.minimizeAction, .minimize)
        XCTAssertEqual(menu.fullScreenTitle, "Enter Full Screen")
    }

    /// A minimized window can only be restored; its application's answer wins
    /// over the preview's last word on it.
    func testAMinimizedWindowCanBeRestored() {
        let menu = SourceWindowMenu(
            state: SourceWindowState(isMinimized: true), isMinimized: false)

        XCTAssertEqual(menu.minimizeTitle, "Restore")
        XCTAssertEqual(menu.minimizeAction, .restore)
        XCTAssertTrue(menu.isMinimizeEnabled)
        XCTAssertFalse(menu.isFullScreenEnabled)
    }

    func testWhatAWindowDoesNotAllowIsDisabled() {
        let menu = SourceWindowMenu(
            state: SourceWindowState(
                canMinimize: false, canToggleFullScreen: false, canClose: false),
            isMinimized: false)

        XCTAssertFalse(menu.isMinimizeEnabled)
        XCTAssertFalse(menu.isFullScreenEnabled)
        XCTAssertFalse(menu.isCloseEnabled)
    }

    /// Before the application answers, or without one, everything is offered.
    func testUntilTheWindowAnswersEverythingIsOffered() {
        let menu = SourceWindowMenu(state: nil, isMinimized: true)

        XCTAssertEqual(menu.minimizeTitle, "Restore")
        XCTAssertTrue(menu.isMinimizeEnabled)
        XCTAssertEqual(menu.fullScreenTitle, "Enter or Exit Full Screen")
        XCTAssertTrue(menu.isFullScreenEnabled)
        XCTAssertTrue(menu.isCloseEnabled)
    }
}

/// Minimizing the other previewed windows of the application switched to, issue #60.
final class MinimizeOtherSourcesTests: XCTestCase {
    private typealias SourceID = SourceManager.SourceID

    /// Processes 1 to 3 are EVE clients, 4 is another application.
    private func bundle(_ processID: pid_t) -> String? {
        switch processID {
        case 1, 2, 3: return "com.ccpgames.eve"
        case 4: return "com.apple.Safari"
        default: return nil
        }
    }

    private func minimized(
        switchingTo processID: pid_t, _ windowID: CGWindowID?, exact: Bool = true,
        previewed: [SourceID], alreadyMinimized: Set<SourceID> = []
    ) -> [SourceID] {
        SourceManager.sourcesToMinimize(
            switchedTo: SourceManager.SwitchTarget(processID: processID, windowID: windowID),
            switchesToExactWindow: exact, previewed: previewed, minimized: alreadyMinimized,
            bundleIdentifier: bundle)
    }

    private let clients = [
        SourceID(processID: 1, windowID: 10), SourceID(processID: 2, windowID: 20),
        SourceID(processID: 3, windowID: 30),
    ]
    private let browser = SourceID(processID: 4, windowID: 40)

    func testTheOtherClientsAreMinimized() {
        XCTAssertEqual(
            minimized(switchingTo: 2, 20, previewed: clients + [browser]),
            [clients[0], clients[2]])
    }

    func testAnotherApplicationsWindowsAreLeftAlone() {
        XCTAssertEqual(minimized(switchingTo: 4, 40, previewed: clients + [browser]), [])
    }

    func testAlreadyMinimizedAndDuplicatedPreviewsAreAskedOnce() {
        XCTAssertEqual(
            minimized(
                switchingTo: 1, 10, previewed: clients + [clients[1], clients[2]],
                alreadyMinimized: [clients[2]]),
            [clients[1]])
    }

    func testAnotherWindowOfTheSameProcessIsMinimized() {
        let second = SourceID(processID: 1, windowID: 11)
        XCTAssertEqual(minimized(switchingTo: 1, 10, previewed: [clients[0], second]), [second])
    }

    /// When the application chooses its window, it may bring forward any of them.
    func testNoWindowOfTheTargetProcessIsMinimizedWhenItChoosesTheWindow() {
        let second = SourceID(processID: 1, windowID: 11)
        let previewed = [clients[0], second, clients[1]]
        XCTAssertEqual(minimized(switchingTo: 1, nil, previewed: previewed), [clients[1]])
        XCTAssertEqual(
            minimized(switchingTo: 1, 10, exact: false, previewed: previewed), [clients[1]])
    }

    func testAnUnknownApplicationMinimizesNothingElse() {
        XCTAssertEqual(
            minimized(
                switchingTo: 9, 90, previewed: clients + [SourceID(processID: 8, windowID: 80)]),
            [])
    }
}

import Combine
import Defaults
import KeyboardShortcuts
import ScreenCaptureKit
import Sparkle
import XCTest

/// Checks on files and defaults that releases depend on.
@MainActor
final class ConfigurationTests: OverviewTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()

    private func infoPlist() throws -> [String: Any] {
        let data = try Data(contentsOf: root.appendingPathComponent("Overview/Info.plist"))
        return try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    func testUpdaterConfiguration() throws {
        let info = try infoPlist()
        XCTAssertEqual(info["SUEnableAutomaticChecks"] as? Bool, true)
        XCTAssertEqual(
            info["SUFeedURL"] as? String,
            "https://williampierce.io/overview/releases/appcast.xml")
        // Changing this key would strand every installed copy.
        XCTAssertEqual(
            info["SUPublicEDKey"] as? String, "fm2kUnJuAO4xV8wvCntVYueLcMgbsrp/U9lhN8UXOJs=")
    }

    func testAppcastIsWellFormedAndOrdered() throws {
        let feed = try XMLDocument(
            contentsOf: root.appendingPathComponent("appcast.xml"), options: [])
        let items = try feed.nodes(forXPath: "//item")
        XCTAssertFalse(items.isEmpty)

        var builds: [String] = []
        for item in items {
            let title = try XCTUnwrap(item.nodes(forXPath: "title").first?.stringValue)
            let url = try item.nodes(forXPath: "enclosure/@url").first?.stringValue
            XCTAssertTrue(url?.contains("/\(title)/") ?? false, "download link of \(title)")
            builds.append(
                try XCTUnwrap(item.nodes(forXPath: "*[local-name()='version']").first?.stringValue))
        }

        let newestFirst = builds.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
        XCTAssertEqual(builds, newestFirst)
        XCTAssertEqual(Set(builds).count, builds.count)
    }

    /// A changed default silently changes behavior for users who never set it.
    ///
    /// Issues #189 and #418: defaults, including update checks on by default.
    func testDefaultSettings() {
        XCTAssertEqual(Defaults[.captureFrameRate], 10)
        XCTAssertEqual(Defaults[.titlePollingRate], 2)
        XCTAssertEqual(Defaults[.windowOpacity], 0.95)
        XCTAssertEqual(Defaults[.defaultWindowWidth], 288)
        XCTAssertEqual(Defaults[.defaultWindowHeight], 162)
        XCTAssertTrue(Defaults[.syncAspectRatio])
        XCTAssertTrue(Defaults[.createOnLaunch])
        XCTAssertFalse(Defaults[.showInDock])
        XCTAssertTrue(Defaults[.saveWindowsOnQuit])
        XCTAssertTrue(Defaults[.restoreWindowsOnLaunch])
        XCTAssertFalse(Defaults[.closeOnCaptureStop])
        XCTAssertFalse(Defaults[.hideActiveWindow])
        XCTAssertFalse(Defaults[.hideInactiveApplications])
        XCTAssertTrue(Defaults[.keepPreviewsOnTop])
        XCTAssertEqual(Defaults[.sourceTitleAlignment], .left)
        XCTAssertFalse(Defaults[.aspectAdjustsWidth])
        XCTAssertTrue(Defaults[.titleFilterTerms].isEmpty)
        XCTAssertTrue(Defaults[.groupSourcesByApplication])
        XCTAssertFalse(Defaults[.sourceIconEnabled])
        XCTAssertFalse(Defaults[.audioMeterEnabled], "audio is captured only on request")
        XCTAssertEqual(Defaults[.audioMeterHold], .untilSwitchedTo)
        XCTAssertEqual(Defaults[.audioMeterSize], .small)
        XCTAssertEqual(Defaults[.audioMeterBackgroundOpacity], 0.35)
        XCTAssertFalse(Defaults[.slowHiddenPreviews])
        XCTAssertFalse(Defaults[.slowFocusedPreviews])
        XCTAssertFalse(Defaults[.minimizesOtherSourcesOnSwitch], "never minimizes unasked")
        XCTAssertFalse(Defaults[.enableBetaUpdates], "stable releases only, unless asked")
        XCTAssertTrue(Defaults[.rememberPreviewSources])
    }

    func testPermissionManagerUsesTheSuppliedCheck() async throws {
        let granted = PermissionManager(accessCheck: {})
        try await granted.ensurePermission()
        XCTAssertEqual(granted.permissionStatus, .granted)

        let denied = deniedPermissionManager()
        do {
            try await denied.ensurePermission()
            XCTFail("expected a refusal")
        } catch {}
        XCTAssertEqual(denied.permissionStatus, .unknown)
    }
}

/// Issue #291.
final class UpdateChannelTests: XCTestCase {
    func testBetaChannelIsOfferedOnlyOnRequest() {
        let channels = UpdateChannels()
        let updater = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: channels, userDriverDelegate: nil
        ).updater
        defer { Defaults.reset(.enableBetaUpdates) }

        Defaults[.enableBetaUpdates] = false
        XCTAssertEqual(channels.allowedChannels(for: updater), [])
        Defaults[.enableBetaUpdates] = true
        XCTAssertEqual(channels.allowedChannels(for: updater), ["beta"])
    }
}

@MainActor
final class PermissionRequestTests: OverviewTestCase {
    /// A second caller must wait for the answer, not carry on as if allowed.
    ///
    /// Issue #273: permission requests are not repeated.
    func testCallersShareOneRequest() async throws {
        var requests = 0
        let manager = PermissionManager(accessCheck: {
            requests += 1
            try await Task.sleep(nanoseconds: 200_000_000)
            throw PermissionError.permissionDenied
        })

        let first = Task { try await manager.ensurePermission() }
        let second = Task { try await manager.ensurePermission() }

        for attempt in [first, second] {
            do {
                try await attempt.value
                XCTFail("neither caller was given permission")
            } catch {}
        }
        XCTAssertEqual(requests, 1)
    }
}

/// Issue #370: the install toggle shows off when automatic checks are off.
@MainActor
final class UpdateToggleTests: XCTestCase {
    func testDownloadToggleShowsOffWhileChecksAreOff() {
        let on = UpdateSettingsSection.downloadToggleIsOn
        XCTAssertTrue(on(true, true))
        XCTAssertFalse(on(true, false))
        XCTAssertFalse(on(false, true), "the saved choice is hidden, not discarded")
        XCTAssertFalse(on(false, false))
    }
}

/// The setup window's permission rows, with macOS stood in for.
@MainActor
final class OnboardingPermissionTests: OverviewTestCase {
    /// Granting Accessibility shows at once, even while the Screen Recording check
    /// is still waiting for macOS, as it does while its prompt is open.
    func testAccessibilityShowsAsAllowedWhileScreenRecordingIsStillBeingChecked() async throws {
        var isTrusted = false
        let coordinator = OnboardingCoordinator(
            isAccessibilityGranted: { isTrusted },
            canListWindows: {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                return false
            },
            askForScreenRecording: {})
        defer { coordinator.completeOnboarding() }

        coordinator.requestScreenRecordingPermission()
        XCTAssertEqual(coordinator.accessibilityPermission, .denied)

        isTrusted = true
        try await waitUntil("Accessibility shows as allowed", timeout: 3) {
            coordinator.accessibilityPermission == .granted
        }
    }

    func testBothPermissionsAreReportedOnceGranted() async throws {
        var isTrusted = false
        var reported: [Bool] = []
        let coordinator = OnboardingCoordinator(
            isAccessibilityGranted: { isTrusted }, canListWindows: { true },
            askForScreenRecording: {})
        coordinator.onPermissionStatusChanged = { reported.append($0) }
        defer { coordinator.completeOnboarding() }

        coordinator.requestScreenRecordingPermission()
        try await waitUntil("Screen Recording shows as allowed") {
            coordinator.screenRecordingPermission == .granted
        }
        XCTAssertFalse(coordinator.hasAllPermissions)

        isTrusted = true
        try await waitUntil("both are reported") { reported.last == true }
        XCTAssertTrue(coordinator.hasAllPermissions)
    }
}

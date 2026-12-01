import SwiftUI
import XCTest

/// Builds and lays out the screens that need no updater. Set
/// TEST_RUNNER_OVERVIEW_SNAPSHOTS to a folder to also write them as images.
@MainActor
final class InterfaceTests: OverviewTestCase {
    func testSettingsTabsAndSetupRender() throws {
        let permission = deniedPermissionManager()
        let sources = SourceManager(permissionManager: permission)
        let previews = PreviewManager(sourceManager: sources, permissionManager: permission)
        let layouts = LayoutManager()
        let windows = WindowManager(
            previewManager: previews, sourceManager: sources,
            permissionManager: permission, layoutManager: layouts)
        let shortcuts = ShortcutManager(sourceManager: sources, previewManager: previews)
        let size = NSSize(width: 560, height: 800)

        try renderView(PreviewSettingsTab(), named: "previews", size: size)
        try renderView(WindowSettingsTab(), named: "windows", size: size)
        try renderView(OverlaySettingsTab(), named: "overlays", size: size)
        try renderView(
            LayoutSettingsTab(windowManager: windows, layoutManager: layouts),
            named: "layouts", size: size)
        try renderView(
            ShortcutSettingsTab(shortcutManager: shortcuts, sourceManager: sources),
            named: "shortcuts", size: size)
        try renderView(
            OnboardingView(coordinator: OnboardingCoordinator()), named: "setup",
            size: NSSize(width: 500, height: 320))
    }

    func testDiagnosticReportIsGenerated() async throws {
        _ = NSApplication.shared
        let permission = deniedPermissionManager()
        let sources = SourceManager(permissionManager: permission)
        let previews = PreviewManager(sourceManager: sources, permissionManager: permission)
        let service = DiagnosticService(
            shortcutManager: ShortcutManager(sourceManager: sources, previewManager: previews),
            layoutManager: LayoutManager())

        let marker = UUID().uuidString
        AppLogger.settings.info("marker \(marker)")

        let report = try await service.generateDiagnosticReport()

        XCTAssertTrue(report.contains(marker), "recent log lines belong in the report")
        let parsed = try JSONSerialization.jsonObject(with: Data(report.utf8))
        let contents = try XCTUnwrap(parsed as? [String: Any])
        XCTAssertNotNil(contents["recentLogs"])
        let system = try XCTUnwrap(contents["system"] as? [String: Any])
        let used = try XCTUnwrap(system["appMemoryMB"] as? Int)
        XCTAssertLessThan(used, try XCTUnwrap(system["physicalMemoryMB"] as? Int))

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("OverviewTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let saved = try await service.saveDiagnosticReport(report, in: folder)
        XCTAssertEqual(saved.pathExtension, "json")
        XCTAssertEqual(try String(contentsOf: saved, encoding: .utf8), report)

        // The notice shown first must say where the report goes and what it holds.
        XCTAssertEqual(saved.deletingLastPathComponent().lastPathComponent, "Overview")
        XCTAssertTrue(DiagnosticService.privacyNotice.contains("Documents > Overview"))
        XCTAssertTrue(DiagnosticService.privacyNotice.contains("titles"))
    }
}

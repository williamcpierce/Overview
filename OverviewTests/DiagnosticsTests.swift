import SwiftUI
import XCTest

/// Issue #343.
final class LogHistoryTests: XCTestCase {
    func testKeepsOnlyTheNewestLines() {
        let history = LogHistory(capacity: 2)
        ["one", "two", "three"].forEach(history.append)
        XCTAssertEqual(history.recent, ["two", "three"])
    }

    func testMessagesStayReadableAndDebugIsLeftOut() {
        let marker = UUID().uuidString
        AppLogger.sources.info("Source selected: '\(marker)'")
        AppLogger.sources.debug("debug \(marker)")

        let lines = LogHistory.shared.recent.filter { $0.contains(marker) }
        XCTAssertEqual(lines.count, 1)
        XCTAssertTrue(lines.first?.contains("info [Sources]") ?? false)
        XCTAssertTrue(lines.first?.contains("Source selected: '\(marker)'") ?? false)
    }
}

/// The report a user can choose to share. It includes window titles.
@MainActor
final class DiagnosticReportTests: OverviewTestCase {
    func testDiagnosticReportIsGenerated() async throws {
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

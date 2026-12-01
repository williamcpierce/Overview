import XCTest

/// Issue #5.
@MainActor
final class StreamSizeTests: XCTestCase {
    private func newSize(_ configured: CGSize?, _ latest: CGSize?) -> CGSize? {
        CaptureCoordinator.newStreamSize(configured: configured, latest: latest)
    }

    func testResizedWindowsGetANewStreamSize() {
        let old = CGSize(width: 800, height: 600)
        let new = CGSize(width: 1000, height: 600)
        XCTAssertEqual(newSize(old, new), new)
    }

    func testUnchangedOrUnusableSizesAreIgnored() {
        let size = CGSize(width: 800, height: 600)
        XCTAssertNil(newSize(size, size))
        XCTAssertNil(newSize(size, CGSize(width: 801, height: 600)))
        XCTAssertNil(newSize(size, .zero))
        XCTAssertNil(newSize(size, nil))
        XCTAssertNil(newSize(nil, size))
    }
}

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

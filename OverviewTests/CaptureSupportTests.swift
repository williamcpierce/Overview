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

    private func streamSize(_ source: CGSize, _ preview: CGSize?) -> CGSize {
        CaptureCoordinator.streamSize(source: source, preview: preview)
    }

    /// A small preview of a large window captures only what it can show.
    func testTheStreamIsNoLargerThanThePreview() {
        let source = CGSize(width: 1920, height: 1080)
        XCTAssertEqual(
            streamSize(source, CGSize(width: 576, height: 324)), CGSize(width: 576, height: 324))
    }

    /// The source's shape is kept, covering a preview of another shape, so that a
    /// stretched preview looks as it did when the whole window was captured.
    func testTheSourceShapeIsKeptAndCoversThePreview() {
        let source = CGSize(width: 1000, height: 500)
        XCTAssertEqual(
            streamSize(source, CGSize(width: 200, height: 200)), CGSize(width: 400, height: 200))
    }

    /// Never more than the source in points, as before; the source size when the
    /// preview's is not known yet.
    func testNeverLargerThanTheSource() {
        let source = CGSize(width: 640, height: 320)
        XCTAssertEqual(streamSize(source, CGSize(width: 2000, height: 1000)), source)
        XCTAssertEqual(streamSize(source, nil), source)
        XCTAssertEqual(streamSize(source, .zero), source)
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

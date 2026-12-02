import SwiftUI
import XCTest

/// Issue #253: a symbol missing on an older macOS draws nothing, without an
/// error, so check the names against Apple's own list of when each appeared.
final class SymbolCompatibilityTests: XCTestCase {
    private let oldestSupported = 13.0
    /// Used only behind an availability check, with a drawn stand-in.
    private let guarded: Set<String> = ["righttriangle.fill"]

    private func firstVersions() throws -> [String: Double] {
        let url = URL(
            fileURLWithPath:
                "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist"
        )
        guard let data = try? Data(contentsOf: url),
            let list = try PropertyListSerialization.propertyList(from: data, format: nil)
                as? [String: Any],
            let years = list["symbols"] as? [String: String],
            let releases = list["year_to_release"] as? [String: [String: String]]
        else {
            throw XCTSkip("This system has no list of symbol versions")
        }

        return years.compactMapValues { year in
            releases[year]?["macOS"].flatMap {
                Double($0.split(separator: ".").prefix(2).joined(separator: "."))
            }
        }
    }

    private func symbolsNamedInTheSources() throws -> Set<String> {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Overview")
        let pattern = try NSRegularExpression(
            pattern: #"(?:systemName|systemImage|systemSymbolName|icon):\s*"([a-z0-9.]+)""#)
        var names: Set<String> = []

        let files = try XCTUnwrap(FileManager.default.enumerator(atPath: sources.path))
        for case let path as String in files where path.hasSuffix(".swift") {
            let text = try String(contentsOf: sources.appendingPathComponent(path), encoding: .utf8)
            let range = NSRange(text.startIndex..., in: text)
            for match in pattern.matches(in: text, range: range) {
                names.insert(String(text[try XCTUnwrap(Range(match.range(at: 1), in: text))]))
            }
        }

        return names
    }

    func testEverySymbolExistsOnTheOldestSupportedSystem() throws {
        let versions = try firstVersions()
        let names = try symbolsNamedInTheSources()
        XCTAssertGreaterThan(names.count, 10, "the sources were not read")

        let tooNew = names.subtracting(guarded).filter {
            (versions[$0] ?? .infinity) > oldestSupported
        }

        XCTAssertEqual(tooNew.sorted(), [])
    }

    /// Chosen in code, so not found by reading the sources.
    func testMenuBarSymbolsExistOnTheOldestSupportedSystem() throws {
        let versions = try firstVersions()
        for (hidingAll, editing) in [(false, false), (true, false), (false, true), (true, true)] {
            let name = PreviewManager.menuBarSymbol(hidingAll: hidingAll, editing: editing)
            XCTAssertLessThanOrEqual(versions[name] ?? .infinity, oldestSupported, name)
        }
    }

    func testStandInsExistWhereTheyAreUsed() throws {
        let versions = try firstVersions()
        for symbol in CompatibleSymbol.all {
            XCTAssertLessThanOrEqual(
                versions[symbol.fallback] ?? .infinity, oldestSupported, symbol.fallback)
            XCTAssertLessThanOrEqual(
                versions[symbol.preferred] ?? .infinity, Double(symbol.preferredSince),
                symbol.preferred)
        }
    }

    func testStandInsAreUsedOnOlderSystems() {
        for symbol in CompatibleSymbol.all {
            XCTAssertEqual(symbol.name(onMacOS: 13), symbol.fallback)
            XCTAssertEqual(symbol.name(onMacOS: symbol.preferredSince), symbol.preferred)
        }
    }

    /// The shape drawn before macOS 14 fills the bottom right half.
    func testTheDrawnEditIndicator() {
        let path = CornerTriangle().path(in: CGRect(x: 0, y: 0, width: 10, height: 10))
        XCTAssertTrue(path.contains(CGPoint(x: 8, y: 8)))
        XCTAssertFalse(path.contains(CGPoint(x: 2, y: 2)))
    }
}

@MainActor
final class DrawnIndicatorTests: OverviewTestCase {
    func testItRenders() throws {
        try renderView(
            CornerTriangle().fill(Color.gray).frame(width: 90, height: 90),
            named: "corner-triangle", size: NSSize(width: 100, height: 100))
    }
}

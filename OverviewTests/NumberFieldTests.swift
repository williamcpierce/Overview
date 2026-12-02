import Defaults
import SwiftUI
import XCTest

/// Issue #262, by typing into the real field.
@MainActor
final class NumberFieldTests: OverviewTestCase {
    private var window: NSWindow!

    override func setUp() async throws {
        try await super.setUp()
        window = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 560, height: 800), styleMask: [.titled],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: WindowSettingsTab())
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(nanoseconds: 500_000_000)
    }

    override func tearDown() async throws {
        window.close()
        try await super.tearDown()
    }

    private func field(showing text: String) throws -> NSTextField {
        func fields(_ view: NSView) -> [NSTextField] {
            ((view as? NSTextField).map { [$0] } ?? []) + view.subviews.flatMap(fields)
        }
        return try XCTUnwrap(
            fields(try XCTUnwrap(window.contentView)).first { $0.stringValue == text })
    }

    /// Selects the field's text and returns its editor, ready for typing.
    private func edit(_ field: NSTextField) async throws -> NSTextView {
        XCTAssertTrue(window.makeFirstResponder(field))
        let editor = try XCTUnwrap(window.fieldEditor(true, for: field) as? NSTextView)
        editor.selectAll(nil)
        try await Task.sleep(nanoseconds: 100_000_000)
        return editor
    }

    private func type(_ text: String, into editor: NSTextView) async throws {
        editor.insertText(text, replacementRange: editor.selectedRange())
        try await Task.sleep(nanoseconds: 400_000_000)
    }

    /// Issue #200 and PR #216: numeric input validation.
    func testAValueCanBeTypedSlowly() async throws {
        let width = try field(showing: "288")
        let editor = try await edit(width)

        try await type("3", into: editor)
        XCTAssertEqual(editor.string, "3", "the first digit must not be replaced")
        XCTAssertEqual(Defaults[.defaultWindowWidth], 288, "nothing applies while typing")

        try await type("00", into: editor)
        XCTAssertTrue(window.makeFirstResponder(nil))

        try await waitUntil("the value applies") { Defaults[.defaultWindowWidth] == 300 }
    }

    /// Issues #200 and #262: validation applies when editing ends.
    func testTheMinimumAppliesWhenEditingEnds() async throws {
        let height = try field(showing: "162")
        let editor = try await edit(height)
        try await type("5", into: editor)

        XCTAssertTrue(window.makeFirstResponder(nil))

        try await waitUntil("the minimum applies") { Defaults[.defaultWindowHeight] == 50 }
        try await waitUntil("and is shown") { height.stringValue == "50" }
    }

    func testParsing() {
        XCTAssertEqual(NumberField.value(of: "300", minimum: 80, otherwise: 1), 300)
        XCTAssertEqual(NumberField.value(of: "3", minimum: 80, otherwise: 1), 80)
        XCTAssertEqual(NumberField.value(of: "", minimum: 80, otherwise: 288), 288)
        XCTAssertEqual(NumberField.value(of: "abc", minimum: 80, otherwise: 288), 288)
        XCTAssertEqual(NumberField.text(for: 288), "288")
    }
}

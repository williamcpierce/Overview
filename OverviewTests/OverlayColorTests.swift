import Defaults
import SwiftUI
import XCTest

/// The focus border's color is a setting that is saved, and can change often.
final class OverlayColorTests: OverviewTestCase {
    private func components(_ color: Color) -> [CGFloat] {
        let rgb = NSColor(color).usingColorSpace(.sRGB) ?? .clear
        return [rgb.redComponent, rgb.greenComponent, rgb.blueComponent, rgb.alphaComponent]
    }

    /// Issue #95: the color is still there when the setting is read from storage again.
    func testTheFocusBorderColorIsSaved() throws {
        let chosen = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6, opacity: 0.8)
        Defaults[.focusBorderColor] = chosen

        let stored = try XCTUnwrap(UserDefaults.standard.object(forKey: "focusBorderColor"))
        XCTAssertNotNil(stored)
        for (a, b) in zip(components(Defaults[.focusBorderColor]), components(chosen)) {
            XCTAssertEqual(a, b, accuracy: 0.01)
        }
    }

    /// Issue #325: the color picker changes the setting many times a second.
    func testChangingTheFocusBorderColorRepeatedlyIsSafe() {
        for step in 0..<500 {
            let value = Double(step % 100) / 100
            Defaults[.focusBorderColor] = Color(.sRGB, red: value, green: 1 - value, blue: 0.5)
        }
        let last = components(Defaults[.focusBorderColor])
        XCTAssertEqual(last[0], 0.99, accuracy: 0.01)
        XCTAssertEqual(last[1], 0.01, accuracy: 0.01)
    }
}

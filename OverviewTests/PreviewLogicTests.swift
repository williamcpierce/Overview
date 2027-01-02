import SwiftUI
import XCTest

final class PreviewVisibilityTests: XCTestCase {
    func testShownByDefault() {
        XCTAssertTrue(PreviewVisibility().isVisible)
    }

    func testHideAllWinsOverEverything() {
        XCTAssertFalse(PreviewVisibility(hideAllPreviews: true, isEditing: true).isVisible)
    }

    func testHidingRules() {
        XCTAssertFalse(PreviewVisibility(hidesInactiveApplications: true).isVisible)
        XCTAssertTrue(
            PreviewVisibility(hidesInactiveApplications: true, isSourceAppFocused: true).isVisible)
        XCTAssertFalse(
            PreviewVisibility(hidesFocusedWindow: true, isSourceWindowFocused: true).isVisible)
        XCTAssertTrue(PreviewVisibility(hidesFocusedWindow: true).isVisible)
    }

    func testAlwaysShownWhileSelectingEditingOrUsingOverview() {
        for keyPath: WritableKeyPath<PreviewVisibility, Bool> in [
            \.isSelectingSource, \.isEditing, \.isOverviewActive,
        ] {
            var state = PreviewVisibility(hidesInactiveApplications: true)
            state[keyPath: keyPath] = true
            XCTAssertTrue(state.isVisible)
        }
    }
}

/// Issue #207.
@MainActor
final class MinimumSizeTests: XCTestCase {
    private func size(_ ratio: CGFloat) -> CGSize {
        PreviewView.minimumSize(lockedAspectRatio: ratio)
    }

    func testUnlockedAndTwoToOne() {
        XCTAssertEqual(size(0), CGSize(width: 100, height: 50))
        XCTAssertEqual(size(2), CGSize(width: 100, height: 50))
    }

    func testBothLimitsKeepTheLockedShape() {
        XCTAssertEqual(size(4), CGSize(width: 200, height: 50))
        XCTAssertEqual(size(0.5), CGSize(width: 100, height: 200))
    }
}

final class TitleOverlayTests: XCTestCase {
    func testCombinedTitle() {
        XCTAssertEqual(
            TitleOverlay.fullTitle(applicationTitle: "App", windowTitle: "Win"), "App: Win")
        XCTAssertEqual(TitleOverlay.fullTitle(applicationTitle: "App", windowTitle: nil), "App")
        XCTAssertEqual(TitleOverlay.fullTitle(applicationTitle: nil, windowTitle: "Win"), "Win")
        XCTAssertNil(TitleOverlay.fullTitle(applicationTitle: nil, windowTitle: nil))
    }

    func testEachTitleTypeShowsItsTitle() {
        func title(_ type: TitleType, _ app: String?, _ window: String?) -> String? {
            TitleOverlay.title(ofType: type, applicationTitle: app, windowTitle: window)
        }
        XCTAssertEqual(title(.windowTitle, "App", "Win"), "Win")
        XCTAssertEqual(title(.appName, "App", "Win"), "App")
        XCTAssertEqual(title(.fullTitle, "App", "Win"), "App: Win")
        XCTAssertNil(title(.appName, nil, "Win"))
    }

    /// An empty title showed as an empty dark box.
    ///
    /// Fixed in 784ffe7.
    func testAnEmptyTitleShowsNothing() {
        XCTAssertNil(
            TitleOverlay.title(ofType: .windowTitle, applicationTitle: "App", windowTitle: ""))
        XCTAssertNil(
            TitleOverlay.title(ofType: .fullTitle, applicationTitle: nil, windowTitle: nil))
    }

    /// Some clients repeat the same prefix on every window, like EVE Online's
    /// "EVE - <character>"; the repeated prefix is noise on a stack of previews.
    func testAListedPrefixIsTrimmedFromTheWindowTitle() {
        XCTAssertEqual(
            TitleOverlay.title(
                ofType: .windowTitle, applicationTitle: nil, windowTitle: "EVE - Eveokado",
                trimmedPrefixes: ["EVE - "]),
            "Eveokado")
    }

    /// Settings stores a prefix without the spaces at its end.
    func testSpacesAfterAPrefixAreTrimmedToo() {
        func title(_ type: TitleType) -> String? {
            TitleOverlay.title(
                ofType: type, applicationTitle: "EVE Online", windowTitle: "EVE - Eveokado",
                trimmedPrefixes: ["EVE -"])
        }

        XCTAssertEqual(title(.windowTitle), "Eveokado")
        XCTAssertEqual(title(.fullTitle), "EVE Online: Eveokado")
    }

    func testTheLongestMatchingPrefixIsTrimmed() {
        XCTAssertEqual(
            TitleOverlay.trimmed("EVE - Eveokado", prefixes: ["E", "EVE - "]),
            "Eveokado")
    }

    func testAWindowWithoutAListedPrefixIsUntouched() {
        XCTAssertEqual(
            TitleOverlay.title(
                ofType: .windowTitle, applicationTitle: nil, windowTitle: "Meeting Notes",
                trimmedPrefixes: ["EVE - "]),
            "Meeting Notes")
    }

    func testATitleThatIsOnlyAPrefixKeepsItsText() {
        XCTAssertEqual(TitleOverlay.trimmed("EVE - ", prefixes: ["EVE - "]), "EVE - ")
        XCTAssertEqual(TitleOverlay.trimmed("EVE - ", prefixes: ["EVE -"]), "EVE - ")
    }

    func testNoListedPrefixesLeavesTheTitleAsItIs() {
        XCTAssertEqual(
            TitleOverlay.title(
                ofType: .windowTitle, applicationTitle: nil, windowTitle: "EVE - Eveokado"),
            "EVE - Eveokado")
    }

    func testTheApplicationTitleIsNotTrimmed() {
        XCTAssertEqual(
            TitleOverlay.title(
                ofType: .appName, applicationTitle: "EVE - Eveokado", windowTitle: nil,
                trimmedPrefixes: ["EVE - "]),
            "EVE - Eveokado")
    }

    func testTheWindowTitleIsAlsoTrimmedWhenBothTitlesAreShown() {
        XCTAssertEqual(
            TitleOverlay.title(
                ofType: .fullTitle, applicationTitle: "EVE Online", windowTitle: "EVE - Eveokado",
                trimmedPrefixes: ["EVE - "]),
            "EVE Online: Eveokado")
    }
}

/// The menu bar icon shows whether previews are hidden or being edited.
final class MenuBarIconTests: XCTestCase {
    private func symbol(_ hidingAll: Bool, _ editing: Bool) -> String {
        PreviewManager.menuBarSymbol(hidingAll: hidingAll, editing: editing)
    }

    func testEachStateHasItsOwnIcon() {
        XCTAssertEqual(symbol(false, false), "square.2.layers.3d.top.filled")
        XCTAssertEqual(symbol(true, false), "square.2.layers.3d")
        XCTAssertEqual(symbol(false, true), "square.3.layers.3d.middle.filled")
        XCTAssertEqual(symbol(true, true), "square.3.layers.3d")
    }
}

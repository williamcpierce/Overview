/*
 Overlay/Views/TitleOverlay.swift
 Overview

 The title shown on a preview: the window's, its application's, or both.
*/

import Defaults
import SwiftUI

struct TitleOverlay: View {
    // Public Properties
    let windowTitle: String?
    let applicationTitle: String?

    // Overlay Settings
    @Default(.sourceTitleEnabled) private var sourceTitleEnabled
    @Default(.sourceTitleFontSize) private var sourceTitleFontSize
    @Default(.sourceTitleBackgroundOpacity) private var sourceTitleBackgroundOpacity
    @Default(.sourceTitleAtTop) private var sourceTitleAtTop
    @Default(.sourceTitleAlignment) private var sourceTitleAlignment
    @Default(.sourceTitleType) private var sourceTitleType
    @Default(.sourceTitleTrimmedPrefixes) private var sourceTitleTrimmedPrefixes

    var body: some View {
        if sourceTitleEnabled,
            let title = Self.title(
                ofType: sourceTitleType, applicationTitle: applicationTitle,
                windowTitle: windowTitle, trimmedPrefixes: sourceTitleTrimmedPrefixes)
        {
            titleContainer(for: title)
        }
    }

    // MARK: - Title Text

    /// The text to show for the chosen title type, with the listed prefixes removed
    /// from the window title, or nil if there is none.
    static func title(
        ofType type: TitleType, applicationTitle: String?, windowTitle: String?,
        trimmedPrefixes: [String] = []
    ) -> String? {
        let title: String?
        switch type {
        case .windowTitle:
            title = windowTitle.map { trimmed($0, prefixes: trimmedPrefixes) }
        case .appName:
            title = applicationTitle
        case .fullTitle:
            title = fullTitle(
                applicationTitle: applicationTitle,
                windowTitle: windowTitle.map { trimmed($0, prefixes: trimmedPrefixes) })
        }
        return title?.isEmpty == false ? title : nil
    }

    /// Some clients repeat the same prefix on every window, like EVE Online's
    /// "EVE - <character>", and a stack of previews then shows it on each title.
    /// The longest matching prefix is removed from the start, with any spaces after
    /// it, since Settings stores a prefix without the ones at its end. A title that
    /// is only a prefix stays as it is.
    static func trimmed(_ title: String, prefixes: [String]) -> String {
        guard
            let prefix =
                prefixes
                .filter({ title.hasPrefix($0) })
                .max(by: { $0.count < $1.count })
        else { return title }
        let rest = title.dropFirst(prefix.count).drop(while: \.isWhitespace)
        return rest.isEmpty ? title : String(rest)
    }

    /// The application's name and the window's title, or whichever there is.
    static func fullTitle(applicationTitle: String?, windowTitle: String?) -> String? {
        switch (applicationTitle, windowTitle) {
        case (.some(let app), .some(let window)):
            return "\(app): \(window)"
        case (.some(let app), .none):
            return app
        case (.none, .some(let window)):
            return window
        default:
            return nil
        }
    }

    // MARK: - Private Views

    private func titleContainer(for title: String) -> some View {
        TitleContainerView(
            title: title,
            fontSize: sourceTitleFontSize,
            backgroundOpacity: sourceTitleBackgroundOpacity,
            isAtTop: sourceTitleAtTop,
            alignment: sourceTitleAlignment
        )
    }

}

private struct TitleContainerView: View {
    // Properties
    let title: String
    let fontSize: Double
    let backgroundOpacity: Double
    let isAtTop: Bool
    let alignment: TitleAlignment

    var body: some View {
        VStack {
            if isAtTop {
                titleBar
                Spacer()
            } else {
                Spacer()
                titleBar
            }
        }
        .padding(5)
    }

    // MARK: - Private Views

    private var titleBar: some View {
        HStack {
            if alignment != .left { Spacer() }
            titleText
            if alignment != .right { Spacer() }
        }
        .padding(5)
    }

    private var titleText: some View {
        Text(title)
            .font(.system(size: fontSize))
            .foregroundColor(.white)
            .padding(4)
            .background(titleBackground)
    }

    private var titleBackground: some View {
        Color.black.opacity(backgroundOpacity)
    }
}

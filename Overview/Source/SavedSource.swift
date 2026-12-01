/*
 Source/SavedSource.swift
 Overview

 Enough about a previewed window to find it again after Overview or the window's
 application has restarted. Based on PR #424 by @tomengland.
*/

import ScreenCaptureKit

/// A window that can be compared with a saved one.
protocol IdentifiableWindow {
    var windowID: CGWindowID { get }
    var title: String? { get }
    var bundleIdentifier: String? { get }
}

extension SCWindow: IdentifiableWindow {}

struct SavedSource: Codable, Equatable {
    var title: String
    var bundleID: String?
    var windowID: UInt32?

    init(title: String, bundleID: String?, windowID: UInt32?) {
        self.title = title
        self.bundleID = bundleID
        self.windowID = windowID
    }

    /// Every field may be missing, since one unreadable window would hide every
    /// saved layout. A source without a title can still match by window ID.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        title = try values.decodeIfPresent(String.self, forKey: .title) ?? ""
        bundleID = try values.decodeIfPresent(String.self, forKey: .bundleID)
        windowID = try values.decodeIfPresent(UInt32.self, forKey: .windowID)
    }

    init?(_ window: some IdentifiableWindow) {
        guard let title = window.title, !title.isEmpty else { return nil }
        self.init(title: title, bundleID: window.bundleIdentifier, windowID: window.windowID)
    }

    /// The live window this refers to, if any. A window is never taken from a
    /// different application, whatever its title.
    ///
    /// The title is preferred to the window ID alone: macOS reuses window IDs after
    /// a restart, and in games the title names the character, which is what a
    /// preview is for. A retitled window is still found by its ID.
    func match<Candidate: IdentifiableWindow>(in candidates: [Candidate]) -> Candidate? {
        let sameApplication = candidates.filter { $0.bundleIdentifier == bundleID }
        let titled = title.isEmpty ? [] : sameApplication.filter { $0.title == title }

        return titled.first { $0.windowID == windowID }
            ?? titled.first
            ?? sameApplication.first { windowID != nil && $0.windowID == windowID }
    }
}

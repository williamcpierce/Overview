/*
 Source/AccessibilityWindowMatch.swift
 Overview

 Picks the Accessibility element for a source window from its application's
 windows.
*/

import CoreGraphics

struct AccessibilityWindowMatch {
    /// What the Accessibility API says about one window of an application.
    struct Candidate: Equatable {
        var windowID: CGWindowID?
        var title: String?
        var frame: CGRect?
    }

    let windowID: CGWindowID
    let title: String?
    let frame: CGRect?

    /// The window with the same number, where the window server gave one.
    /// Otherwise, among windows whose number is unknown, the only one with this
    /// title and frame, then the only one with this title. Two windows that look
    /// alike, such as two game clients before logging in, are never guessed
    /// between.
    func index(in candidates: [Candidate]) -> Int? {
        if let index = candidates.firstIndex(where: { $0.windowID == windowID }) {
            return index
        }

        guard let title, !title.isEmpty else { return nil }

        // A candidate with another number is certainly another window.
        let titled = candidates.indices.filter {
            candidates[$0].windowID == nil && candidates[$0].title == title
        }

        if let frame {
            let framed = titled.filter {
                candidates[$0].frame.map { Self.isClose($0, frame) } ?? false
            }
            if framed.count == 1 {
                return framed[0]
            }
        }

        return titled.count == 1 ? titled[0] : nil
    }

    /// The window server and the Accessibility API can round a frame differently.
    static func isClose(_ first: CGRect, _ second: CGRect) -> Bool {
        let tolerance: CGFloat = 2
        return abs(first.minX - second.minX) <= tolerance
            && abs(first.minY - second.minY) <= tolerance
            && abs(first.width - second.width) <= tolerance
            && abs(first.height - second.height) <= tolerance
    }
}

/*
 Source/WindowCensus.swift
 Overview

 What the window server says about every window: its title and its frame. Cheap
 enough to read several times a second, unlike ScreenCaptureKit's list of windows.
*/

import CoreGraphics
import Foundation

struct WindowCensus: Equatable {
    struct Entry: Equatable {
        let title: String?
        let frame: CGRect
    }

    /// A window is told apart by its application as well as its number, as sources are.
    struct WindowID: Hashable {
        let processID: pid_t
        let windowID: CGWindowID
    }

    let entries: [WindowID: Entry]

    init(entries: [WindowID: Entry] = [:]) {
        self.entries = entries
    }

    /// From the window server's description of windows, as
    /// `CGWindowListCopyWindowInfo` returns it.
    init(windowInfo: [[CFString: Any]]) {
        var entries: [WindowID: Entry] = [:]
        for window in windowInfo {
            guard let processID = (window[kCGWindowOwnerPID] as? Int).map({ pid_t($0) }),
                let number = (window[kCGWindowNumber] as? Int).map({ CGWindowID($0) }),
                let bounds = window[kCGWindowBounds] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { continue }

            // A window with no title reports an empty one or none at all.
            let title = (window[kCGWindowName] as? String).flatMap { $0.isEmpty ? nil : $0 }
            entries[WindowID(processID: processID, windowID: number)] = Entry(
                title: title, frame: frame)
        }
        self.entries = entries
    }

    /// Every window, on screen or not. Titles are readable only with Screen Recording
    /// permission, which is also what a preview needs.
    static func current() -> WindowCensus {
        let windows =
            CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[CFString: Any]] ?? []
        return WindowCensus(windowInfo: windows)
    }

    var titles: [WindowID: String] {
        entries.compactMapValues(\.title)
    }

    var sizes: [WindowID: CGSize] {
        entries.mapValues(\.frame.size)
    }
}

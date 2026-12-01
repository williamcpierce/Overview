/*
 Layout/LayoutFollowing.swift
 Overview

 Which previews of the layouts that open with their windows should open now. It
 only compares lists, so it is tested without windows.
*/

import CoreGraphics
import Foundation

enum LayoutFollowing {
    /// One preview of one layout.
    struct Entry: Hashable {
        let layoutID: UUID
        let index: Int
    }

    struct Opening<Window> {
        let entry: Entry
        let saved: SavedWindow
        let window: Window
    }

    /// - Parameters:
    ///   - showing: Entries whose preview is open and capturing.
    ///   - previewed: Windows some preview is capturing.
    ///   - lastOpened: The window each entry last opened a preview for. An entry is
    ///     not opened for that window again, so a preview the user closed stays
    ///     closed until its window has gone and come back.
    static func openings<Window: IdentifiableWindow>(
        layouts: [Layout], windows: [Window], showing: Set<Entry>,
        previewed: Set<CGWindowID>, lastOpened: [Entry: CGWindowID]
    ) -> [Opening<Window>] {
        var taken = previewed
        var openings: [Opening<Window>] = []

        for layout in layouts where layout.opensWithWindows {
            for (index, saved) in layout.windows.enumerated() {
                let entry = Entry(layoutID: layout.id, index: index)
                guard let source = saved.source, !showing.contains(entry) else { continue }

                // Windows already shown are left out, so that two entries with the
                // same title, such as two game clients not yet logged in, each get one.
                let free = windows.filter { !taken.contains($0.windowID) }
                guard let window = source.match(in: free), lastOpened[entry] != window.windowID
                else { continue }

                taken.insert(window.windowID)
                openings.append(Opening(entry: entry, saved: saved, window: window))
            }
        }
        return openings
    }
}

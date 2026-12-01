/*
 Window/PreviewWindow.swift
 Overview

 AppKit keeps windows below the menu bar. Previews are often wanted over it, for
 instance around a full screen game, so they are only kept within the displays.
 Based on PR #424 by @tomengland.
*/

import AppKit

final class PreviewWindow: NSWindow {
    /// The smallest a preview can be, before its source's shape is applied.
    static let minimumSize = CGSize(width: 100, height: 50)

    /// How much of an oversized window must stay on the desktop, to be grabbed.
    private let minimumVisible: CGFloat = 50

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        constrain(frameRect, to: NSScreen.screens.map(\.frame))
    }

    func constrain(_ frame: NSRect, to screens: [NSRect]) -> NSRect {
        let desktop = screens.reduce(NSRect.null) { $0.union($1) }
        guard !desktop.isNull, !desktop.isEmpty else { return frame }

        func origin(_ value: CGFloat, length: CGFloat, low: CGFloat, high: CGFloat) -> CGFloat {
            if length <= high - low {
                return min(max(value, low), high - length)
            }
            return min(max(value, low + minimumVisible - length), high - minimumVisible)
        }

        var result = frame
        result.origin.x = origin(
            frame.minX, length: frame.width, low: desktop.minX, high: desktop.maxX)
        result.origin.y = origin(
            frame.minY, length: frame.height, low: desktop.minY, high: desktop.maxY)
        return result
    }
}

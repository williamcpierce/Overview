/*
 Settings/Components/ColorPanelPlacement.swift
 Overview

 The shared color panel otherwise opens in a corner of the screen, and below
 the settings window and previews.
*/

import AppKit

enum ColorPanelPlacement {
    /// Beside the window, on its right where there is room, with the tops level.
    static func origin(
        panelSize: NSSize, beside window: NSRect, within screen: NSRect
    ) -> NSPoint {
        var x = window.maxX + 8
        if x + panelSize.width > screen.maxX {
            x = window.minX - panelSize.width - 8
        }

        return NSPoint(
            x: min(max(x, screen.minX), screen.maxX - panelSize.width),
            y: min(max(window.maxY - panelSize.height, screen.minY), screen.maxY - panelSize.height)
        )
    }

    @MainActor
    static func place(_ panel: NSPanel, beside window: NSWindow) {
        panel.level = window.level + 1

        guard !panel.isVisible, let screen = window.screen ?? NSScreen.main else { return }
        panel.setFrameOrigin(
            origin(panelSize: panel.frame.size, beside: window.frame, within: screen.visibleFrame))
    }
}

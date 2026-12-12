/*
 Window/Services/WindowConfigurationService.swift
 Overview

 Creates preview windows and sets how they behave: level, editing, Mission
 Control and desktops.
*/

import SwiftUI

final class WindowConfigurationService {
    // Constants
    private struct Constants {
        static let statusBarOffset: Int = 1

        struct Window {
            static let defaultStyleMask: NSWindow.StyleMask = .fullSizeContentView
            static let defaultBackgroundColor: NSColor = .clear
            static let defaultIsMovable: Bool = true
        }
    }

    // Dependencies
    private let logger = AppLogger.interface

    func createWindow(with frame: NSRect) throws -> NSWindow {
        let window = PreviewWindow(
            contentRect: frame,
            styleMask: Constants.Window.defaultStyleMask,
            backing: .buffered,
            defer: false
        )

        guard validateWindow(window) else {
            logger.error("Window creation failed: invalid window")
            throw WindowManagerError.windowCreationFailed
        }

        return window
    }

    func applyConfiguration(
        to window: NSWindow,
        hasShadow: Bool,
        level: NSWindow.Level = .statusBar + Constants.statusBarOffset
    ) {
        window.hasShadow = hasShadow
        window.backgroundColor = Constants.Window.defaultBackgroundColor
        window.isMovableByWindowBackground = Constants.Window.defaultIsMovable
        window.level = level
    }

    /// On top means above the menu bar, also while editing, so that a preview
    /// dragged over the menu bar stays visible.
    func previewLevel(keepOnTop: Bool) -> NSWindow.Level {
        keepOnTop ? .statusBar + Constants.statusBarOffset : .normal
    }

    func updateResizability(_ window: NSWindow, isEditable: Bool) {
        var newStyleMask: NSWindow.StyleMask = Constants.Window.defaultStyleMask

        if isEditable {
            newStyleMask.insert(.resizable)
        }

        guard window.styleMask != newStyleMask else { return }

        window.styleMask = newStyleMask
        logger.debug("Window resizability updated: editable=\(isEditable)")
    }

    func updateMovability(_ window: NSWindow, isMovable: Bool) {
        guard window.isMovable != isMovable else { return }

        window.isMovable = isMovable
        logger.debug("Window movability updated: movable=\(isMovable)")
    }

    /// On every desktop, a full screen application's included: `.canJoinAllSpaces`
    /// alone leaves previews off those, so the preview of the application in front
    /// there vanished with all the others.
    func updateAllDesktops(_ window: NSWindow, joinsAll: Bool) {
        let allDesktops: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let behavior =
            joinsAll
            ? window.collectionBehavior.union(allDesktops)
            : window.collectionBehavior.subtracting(allDesktops)
        guard behavior != window.collectionBehavior else { return }

        window.collectionBehavior = behavior
        logger.debug("All desktops updated: joinsAll=\(joinsAll)")
    }

    /// Shown in Mission Control like an ordinary window, or hidden while it is
    /// open. Both are set explicitly: without either, macOS decides by the window's
    /// level, so for previews kept on top, removing `.managed` changed nothing.
    func updateMissionControl(_ window: NSWindow, isManaged: Bool) {
        let behavior = Self.behavior(window.collectionBehavior, showsInMissionControl: isManaged)
        guard behavior != window.collectionBehavior else { return }

        window.collectionBehavior = behavior
        logger.debug("Mission Control management updated: managed=\(isManaged)")
    }

    /// The behaviors are mutually exclusive; AppKit raises an exception for two.
    static func behavior(
        _ behavior: NSWindow.CollectionBehavior, showsInMissionControl: Bool
    ) -> NSWindow.CollectionBehavior {
        var result = behavior
        result.remove([.managed, .transient, .stationary])
        result.insert(showsInMissionControl ? .managed : .transient)
        return result
    }

    // MARK: - Private Methods

    private func validateWindow(_ window: NSWindow) -> Bool {
        window.contentView != nil && window.frame.size.width > 0 && window.frame.size.height > 0
    }
}

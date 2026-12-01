/*
 Window/WindowInteraction.swift
 Overview

 Created by William Pierce on 10/13/24.

 Manages user interaction with preview windows, including context menus
 and edit mode toggling functionality.
*/

import SwiftUI

struct WindowInteraction: NSViewRepresentable {

    // Bindings
    @Binding var editModeEnabled: Bool
    @Binding var isSelectionViewVisible: Bool

    // Actions
    let onEditModeToggle: () -> Void
    let onSourceWindowFocus: () -> Void
    let teardownCapture: () async -> Void
    let onClose: () -> Void
    let onDuplicate: () -> Void

    func makeNSView(context: Context) -> NSView {
        let handler = WindowInteractionHandler()
        handler.onEditModeToggle = onEditModeToggle
        handler.onSourceWindowFocus = onSourceWindowFocus
        handler.onStopCapture = { Task { @MainActor in await teardownCapture() } }
        handler.onDuplicateWindow = onDuplicate
        handler.onCloseWindow = {
            Task { @MainActor in
                await teardownCapture()
                onClose()
            }
        }
        handler.updateState(
            editModeEnabled: editModeEnabled, isSelectionVisible: isSelectionViewVisible)
        return handler
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let handler = nsView as? WindowInteractionHandler else { return }
        handler.updateState(
            editModeEnabled: editModeEnabled, isSelectionVisible: isSelectionViewVisible)
    }
}

private final class WindowInteractionHandler: NSView, NSMenuDelegate {
    // Dependencies
    private let logger = AppLogger.interface

    // Menu Items
    private let editModeItem: NSMenuItem
    private let stopCaptureItem: NSMenuItem
    private let contextMenu: NSMenu

    // State
    private var editModeEnabled = false
    private var isSelectionVisible = false

    // Actions
    var onEditModeToggle: (() -> Void)?
    var onSourceWindowFocus: (() -> Void)?
    var onStopCapture: (() -> Void)?
    var onCloseWindow: (() -> Void)?
    var onDuplicateWindow: (() -> Void)?

    override init(frame: NSRect) {
        editModeItem = NSMenuItem(
            title: "Edit Mode", action: #selector(toggleEditMode), keyEquivalent: "")
        stopCaptureItem = NSMenuItem(
            title: "Stop Capture", action: #selector(stopCapture), keyEquivalent: "")
        let duplicateItem = NSMenuItem(
            title: "Duplicate Window", action: #selector(duplicateWindow), keyEquivalent: "")
        let closeItem = NSMenuItem(
            title: "Close Window", action: #selector(closeWindow), keyEquivalent: "")

        contextMenu = NSMenu()
        contextMenu.autoenablesItems = false

        super.init(frame: frame)

        editModeItem.target = self
        stopCaptureItem.target = self
        closeItem.target = self
        duplicateItem.target = self

        contextMenu.addItem(editModeItem)
        contextMenu.addItem(stopCaptureItem)
        contextMenu.addItem(duplicateItem)
        contextMenu.addItem(NSMenuItem.separator())
        contextMenu.addItem(closeItem)

        contextMenu.delegate = self
        menu = contextMenu
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func updateState(editModeEnabled: Bool, isSelectionVisible: Bool) {
        self.editModeEnabled = editModeEnabled
        self.isSelectionVisible = isSelectionVisible

        editModeItem.state = editModeEnabled ? .on : .off
        stopCaptureItem.isEnabled = !isSelectionVisible
    }

    override func mouseDown(with event: NSEvent) {
        if editModeEnabled {
            // Start the drag explicitly rather than relying on
            // `isMovableByWindowBackground`, which needs the click to travel up the
            // responder chain to the window. This view overrides `mouseDown`, so that
            // only happened while the capture overlay sat in front of it, leaving
            // previews without an active capture impossible to move.
            window?.performDrag(with: event)
            return
        }

        if !isSelectionVisible {
            onSourceWindowFocus?()
            return
        }

        super.mouseDown(with: event)
    }

    func menuWillOpen(_ menu: NSMenu) {
        stopCaptureItem.isEnabled = !isSelectionVisible
    }

    @objc private func toggleEditMode() { onEditModeToggle?() }
    @objc private func stopCapture() { onStopCapture?() }
    @objc private func closeWindow() { onCloseWindow?() }
    @objc private func duplicateWindow() { onDuplicateWindow?() }
}

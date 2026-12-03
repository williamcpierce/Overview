/*
 Window/WindowInteraction.swift
 Overview

 Clicks on a preview: switching to its source, dragging in edit mode, and the
 right-click menu.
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

/// Where a window goes as the pointer drags it: it keeps its offset from the
/// pointer, in screen coordinates.
struct WindowDrag {
    let pointer: NSPoint
    let origin: NSPoint

    func origin(movedTo current: NSPoint) -> NSPoint {
        NSPoint(x: origin.x + current.x - pointer.x, y: origin.y + current.y - pointer.y)
    }
}

private final class WindowInteractionHandler: NSView, NSMenuDelegate {
    // Menu Items
    private let editModeItem: NSMenuItem
    private let stopCaptureItem: NSMenuItem
    private let contextMenu: NSMenu

    // State
    private var editModeEnabled = false
    private var isSelectionVisible = false
    private var drag: WindowDrag?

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
            // The window is moved here, by the pointer's travel, rather than with
            // `performDrag` or `isMovableByWindowBackground`: neither moves a
            // preview that is still showing its source list.
            drag = window.map {
                WindowDrag(pointer: NSEvent.mouseLocation, origin: $0.frame.origin)
            }
            return
        }

        if !isSelectionVisible {
            onSourceWindowFocus?()
            return
        }

        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard editModeEnabled, let window, let drag else {
            super.mouseDragged(with: event)
            return
        }

        window.setFrameOrigin(drag.origin(movedTo: NSEvent.mouseLocation))
    }

    override func mouseUp(with event: NSEvent) {
        drag = nil
        super.mouseUp(with: event)
    }

    func menuWillOpen(_ menu: NSMenu) {
        stopCaptureItem.isEnabled = !isSelectionVisible
    }

    @objc private func toggleEditMode() { onEditModeToggle?() }
    @objc private func stopCapture() { onStopCapture?() }
    @objc private func closeWindow() { onCloseWindow?() }
    @objc private func duplicateWindow() { onDuplicateWindow?() }
}

/*
 Window/WindowInteraction.swift
 Overview

 Clicks on a preview: switching to its source, dragging in edit mode, and the
 right-click menu, which can also minimize, restore, close or make full screen
 the source window.
*/

import SwiftUI

struct WindowInteraction: NSViewRepresentable {

    // Bindings
    @Binding var editModeEnabled: Bool
    @Binding var isSelectionViewVisible: Bool
    var isSourceMinimized: Bool = false

    // Actions
    let onEditModeToggle: () -> Void
    let onSourceWindowFocus: () -> Void
    var onSourceAction: (SourceWindowAction) -> Void = { _ in }
    var sourceWindowState: () async -> SourceWindowState? = { nil }
    let teardownCapture: () async -> Void
    let onClose: () -> Void
    let onDuplicate: () -> Void

    func makeNSView(context: Context) -> NSView {
        let handler = WindowInteractionHandler()
        handler.onEditModeToggle = onEditModeToggle
        handler.onSourceWindowFocus = onSourceWindowFocus
        handler.onSourceAction = onSourceAction
        handler.sourceWindowState = sourceWindowState
        handler.onStopCapture = { Task { @MainActor in await teardownCapture() } }
        handler.onDuplicateWindow = onDuplicate
        handler.onCloseWindow = {
            Task { @MainActor in
                await teardownCapture()
                onClose()
            }
        }
        handler.updateState(
            editModeEnabled: editModeEnabled, isSelectionVisible: isSelectionViewVisible,
            isSourceMinimized: isSourceMinimized)
        return handler
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let handler = nsView as? WindowInteractionHandler else { return }
        handler.updateState(
            editModeEnabled: editModeEnabled, isSelectionVisible: isSelectionViewVisible,
            isSourceMinimized: isSourceMinimized)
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

/// The Source Window submenu for what is known of the window. Until its
/// application has answered, every item is offered, as before it was asked.
struct SourceWindowMenu: Equatable {
    var minimizeTitle: String
    var minimizeAction: SourceWindowAction
    var isMinimizeEnabled = true
    var fullScreenTitle = "Enter or Exit Full Screen"
    var isFullScreenEnabled = true
    var isCloseEnabled = true

    init(state: SourceWindowState?, isMinimized: Bool) {
        let isMinimized = state?.isMinimized ?? isMinimized
        minimizeTitle = isMinimized ? "Restore" : "Minimize"
        minimizeAction = isMinimized ? .restore : .minimize
        guard let state else { return }

        isMinimizeEnabled = state.allows(minimizeAction)
        fullScreenTitle = state.isFullScreen ? "Exit Full Screen" : "Enter Full Screen"
        isFullScreenEnabled = state.allows(.toggleFullScreen)
        isCloseEnabled = state.allows(.close)
    }
}

private final class WindowInteractionHandler: NSView, NSMenuDelegate {
    // Menu Items
    private let editModeItem: NSMenuItem
    private let stopCaptureItem: NSMenuItem
    private let sourceWindowItem: NSMenuItem
    private let minimizeItem: NSMenuItem
    private let fullScreenItem: NSMenuItem
    private let closeSourceItem: NSMenuItem
    private let contextMenu: NSMenu

    // State
    private var editModeEnabled = false
    private var isSelectionVisible = false
    private var isSourceMinimized = false
    private var sourceMenu = SourceWindowMenu(state: nil, isMinimized: false)
    private var sourceStateTask: Task<Void, Never>?
    private var drag: WindowDrag?

    // Actions
    var onEditModeToggle: (() -> Void)?
    var onSourceWindowFocus: (() -> Void)?
    var onStopCapture: (() -> Void)?
    var onCloseWindow: (() -> Void)?
    var onDuplicateWindow: (() -> Void)?
    var onSourceAction: ((SourceWindowAction) -> Void)?
    var sourceWindowState: (() async -> SourceWindowState?)?

    override init(frame: NSRect) {
        editModeItem = NSMenuItem(
            title: "Edit Mode", action: #selector(toggleEditMode), keyEquivalent: "")
        stopCaptureItem = NSMenuItem(
            title: "Stop Capture", action: #selector(stopCapture), keyEquivalent: "")
        let duplicateItem = NSMenuItem(
            title: "Duplicate Window", action: #selector(duplicateWindow), keyEquivalent: "")
        let closeItem = NSMenuItem(
            title: "Close Window", action: #selector(closeWindow), keyEquivalent: "")

        minimizeItem = NSMenuItem(
            title: "Minimize", action: #selector(minimizeOrRestoreSource), keyEquivalent: "")
        fullScreenItem = NSMenuItem(
            title: "Enter or Exit Full Screen", action: #selector(toggleSourceFullScreen),
            keyEquivalent: "")
        closeSourceItem = NSMenuItem(
            title: "Close", action: #selector(closeSource), keyEquivalent: "")
        let sourceMenu = NSMenu()
        sourceMenu.autoenablesItems = false
        sourceWindowItem = NSMenuItem(title: "Source Window", action: nil, keyEquivalent: "")
        sourceWindowItem.submenu = sourceMenu

        contextMenu = NSMenu()
        contextMenu.autoenablesItems = false

        super.init(frame: frame)

        editModeItem.target = self
        stopCaptureItem.target = self
        closeItem.target = self
        duplicateItem.target = self
        minimizeItem.target = self
        fullScreenItem.target = self
        closeSourceItem.target = self

        sourceMenu.addItem(minimizeItem)
        sourceMenu.addItem(fullScreenItem)
        sourceMenu.addItem(NSMenuItem.separator())
        sourceMenu.addItem(closeSourceItem)

        contextMenu.addItem(editModeItem)
        contextMenu.addItem(stopCaptureItem)
        contextMenu.addItem(duplicateItem)
        contextMenu.addItem(sourceWindowItem)
        contextMenu.addItem(NSMenuItem.separator())
        contextMenu.addItem(closeItem)

        contextMenu.delegate = self
        menu = contextMenu
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func updateState(editModeEnabled: Bool, isSelectionVisible: Bool, isSourceMinimized: Bool) {
        self.editModeEnabled = editModeEnabled
        self.isSelectionVisible = isSelectionVisible
        self.isSourceMinimized = isSourceMinimized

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

    /// Acting on the source window needs Accessibility permission, which can be
    /// withdrawn at any time, so it is checked as the menu opens. The window is
    /// asked what it allows then too, in the background, and the open menu
    /// follows its answer: a full screen window cannot be minimized.
    func menuWillOpen(_ menu: NSMenu) {
        guard menu === contextMenu else { return }
        stopCaptureItem.isEnabled = !isSelectionVisible
        let canActOnSource = !isSelectionVisible && AccessibilityPermission.isGranted
        sourceWindowItem.isEnabled = canActOnSource
        show(SourceWindowMenu(state: nil, isMinimized: isSourceMinimized))

        sourceStateTask?.cancel()
        guard canActOnSource, let sourceWindowState else { return }
        sourceStateTask = Task { @MainActor [weak self] in
            let state = await sourceWindowState()
            guard let self, !Task.isCancelled, let state else { return }
            self.show(SourceWindowMenu(state: state, isMinimized: self.isSourceMinimized))
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === contextMenu else { return }
        sourceStateTask?.cancel()
        sourceStateTask = nil
    }

    private func show(_ menu: SourceWindowMenu) {
        sourceMenu = menu
        minimizeItem.title = menu.minimizeTitle
        minimizeItem.isEnabled = menu.isMinimizeEnabled
        fullScreenItem.title = menu.fullScreenTitle
        fullScreenItem.isEnabled = menu.isFullScreenEnabled
        closeSourceItem.isEnabled = menu.isCloseEnabled
    }

    @objc private func toggleEditMode() { onEditModeToggle?() }
    @objc private func stopCapture() { onStopCapture?() }
    @objc private func closeWindow() { onCloseWindow?() }
    @objc private func duplicateWindow() { onDuplicateWindow?() }
    @objc private func minimizeOrRestoreSource() {
        onSourceAction?(sourceMenu.minimizeAction)
    }
    @objc private func toggleSourceFullScreen() { onSourceAction?(.toggleFullScreen) }
    @objc private func closeSource() { onSourceAction?(.close) }
}

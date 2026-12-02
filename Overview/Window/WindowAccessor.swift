/*
 Window/WindowAccessor.swift
 Overview

 Applies the window settings of a preview to its window whenever the preview's
 view updates. SwiftUI offers no other way to reach the window.
*/

import SwiftUI

struct WindowAccessor: NSViewRepresentable {
    // Constants
    private struct Constants {
        /// Window settings follow the edit state after this delay, once SwiftUI
        /// has finished laying out the window.
        static let settleDelay: TimeInterval = 0.1
    }

    // Dependencies
    @Binding var aspectRatio: CGFloat
    @ObservedObject var captureCoordinator: CaptureCoordinator
    @ObservedObject var previewManager: PreviewManager
    let syncAspectRatio: Bool
    let aspectAdjustsWidth: Bool
    let keepPreviewsOnTop: Bool
    // Passed in rather than read here: this view updates only when its values
    // change, so a setting read from storage would wait for something else to.
    let hasShadow: Bool
    /// The whole window's opacity, so the picture and its overlays fade as one.
    let alphaValue: CGFloat
    let showsInMissionControl: Bool
    let showsOnAllDesktops: Bool
    private let configService = WindowServices.shared.windowConfiguration
    private let aspectService = WindowServices.shared.windowAspect
    private let logger = AppLogger.interface

    // MARK: - NSViewRepresentable

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        logger.debug("Created window accessor view")
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let window = validateWindowState(nsView) else { return }

        DispatchQueue.main.async {
            synchronizeWindowState(window)
        }
    }

    // MARK: - Private Methods

    private func validateWindowState(_ view: NSView) -> NSWindow? {
        guard view.window != nil, view.superview != nil else {
            logger.debug("Invalid window state detected")
            return nil
        }
        return view.window
    }

    private func synchronizeWindowState(_ window: NSWindow) {
        synchronizeEditableState(window)

        DispatchQueue.main.asyncAfter(deadline: .now() + Constants.settleDelay) {
            synchronizeLayoutAndBehavior(window)
        }
    }

    private func synchronizeEditableState(_ window: NSWindow) {
        configService.updateResizability(window, isEditable: previewManager.editModeEnabled)
        configService.updateMovability(window, isMovable: previewManager.editModeEnabled)
        if window.alphaValue != alphaValue {
            window.alphaValue = alphaValue
        }
    }

    private func synchronizeLayoutAndBehavior(_ window: NSWindow) {
        window.level = configService.previewLevel(keepOnTop: keepPreviewsOnTop)
        if window.hasShadow != hasShadow {
            window.hasShadow = hasShadow
            window.invalidateShadow()
        }

        aspectService.synchronizeAspectRatio(
            for: window,
            aspectRatio: aspectRatio,
            isCapturing: captureCoordinator.isCapturing,
            isEnabled: syncAspectRatio,
            adjustsWidth: aspectAdjustsWidth
        )

        configService.updateMissionControl(window, isManaged: showsInMissionControl)
        configService.updateAllDesktops(window, joinsAll: showsOnAllDesktops)
    }
}

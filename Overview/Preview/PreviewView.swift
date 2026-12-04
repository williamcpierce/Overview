/*
 Preview/PreviewView.swift
 Overview

 One preview window's content: the source list or the capture, with its
 overlays, and the rules for when it is shown.
*/

import Defaults
import SwiftUI

struct PreviewView: View {
    // Dependencies
    @ObservedObject private var previewManager: PreviewManager
    // Not observed: it publishes every window's title and size, and a change in any
    // window on the system would redraw every preview. Only the part used is followed.
    private let sourceManager: SourceManager
    @ObservedObject private var captureCoordinator: CaptureCoordinator
    private let logger = AppLogger.interface
    let onClose: () -> Void
    let onDuplicate: () -> Void

    // Private State
    @State private var isSelectionViewVisible: Bool = true
    @State private var isPreviewVisible: Bool = true
    @State private var previewAspectRatio: CGFloat = 0
    @State private var isOverviewActive: Bool

    // Preview Settings
    @Default(.captureFrameRate) private var captureFrameRate
    @Default(.hideInactiveApplications) private var hideInactiveApplications
    @Default(.hideActiveWindow) private var hideActiveWindow
    @Default(.slowHiddenPreviews) private var slowHiddenPreviews
    @Default(.slowFocusedPreviews) private var slowFocusedPreviews

    // Window Settings
    @Default(.closeOnCaptureStop) private var closeOnCaptureStop
    @Default(.syncAspectRatio) private var syncAspectRatio
    @Default(.aspectAdjustsWidth) private var aspectAdjustsWidth
    @Default(.keepPreviewsOnTop) private var keepPreviewsOnTop
    @Default(.windowShadowEnabled) private var windowShadowEnabled
    @Default(.windowOpacity) private var windowOpacity
    @Default(.managedByMissionControl) private var managedByMissionControl
    @Default(.assignPreviewsToAllDesktops) private var assignPreviewsToAllDesktops

    // Overlay Settings
    @Default(.audioMeterEnabled) private var audioMeterEnabled

    init(
        previewManager: PreviewManager,
        sourceManager: SourceManager,
        captureCoordinator: CaptureCoordinator,
        onClose: @escaping () -> Void,
        onDuplicate: @escaping () -> Void = {}
    ) {
        self.previewManager = previewManager
        self.sourceManager = sourceManager
        _isOverviewActive = State(initialValue: sourceManager.isOverviewActive)
        self.captureCoordinator = captureCoordinator
        self.onClose = onClose
        self.onDuplicate = onDuplicate
    }

    var body: some View {
        GeometryReader { geometry in
            previewContentStack(in: geometry)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .aspectRatio(previewAspectRatio, contentMode: .fit)
                .background(previewInteractionLayer)
                .background(previewBackgroundLayer)
                .background(windowConfigurationLayer)
                .overlay(EditIndicatorOverlay(isEditModeEnabled: previewManager.editModeEnabled))
                .overlay(
                    CloseButtonOverlay(
                        isEditModeEnabled: previewManager.editModeEnabled,
                        isSelectionViewVisible: isSelectionViewVisible,
                        teardownCapture: teardownCapture,
                        onClose: onClose
                    )
                )
                .opacity(isPreviewVisible ? 1 : 0)
        }
        .frame(minWidth: minimumSize.width, minHeight: minimumSize.height)
        .onAppear {
            // A duplicated preview may already be capturing by the time it appears.
            if captureCoordinator.isCapturing {
                isSelectionViewVisible = false
            }
            setupCapture()
        }
        .onDisappear(perform: teardownCapture)
        .onChange(of: captureCoordinator.frameSize) { newSize in
            updatePreviewDimensions(to: newSize)
        }
        .onChange(of: captureCoordinator.isCapturing) { _ in
            updateViewState()
        }
        .onChange(of: previewManager.editModeEnabled) { _ in
            updatePreviewVisibility()
        }
        .onChange(of: captureCoordinator.isSourceAppFocused) { _ in
            updatePreviewVisibility()
        }
        .onChange(of: captureCoordinator.isSourceWindowFocused) { _ in
            updatePreviewVisibility()
        }
        // Published before the value changes, so keep the value received.
        .onReceive(sourceManager.$isOverviewActive) { isOverviewActive = $0 }
        .onChange(of: isOverviewActive) { _ in
            updatePreviewVisibility()
        }
        .onChange(of: hideInactiveApplications) { _ in
            updatePreviewVisibility()
        }
        .onChange(of: hideActiveWindow) { _ in
            updatePreviewVisibility()
        }
        .onChange(of: previewManager.hideAllPreviews) { _ in
            updatePreviewVisibility()
        }
        .onChange(of: captureFrameRate) { _ in
            updateStreamConfiguration()
        }
        .onChange(of: slowHiddenPreviews) { _ in
            updateStreamConfiguration()
        }
        .onChange(of: slowFocusedPreviews) { _ in
            updateStreamConfiguration()
        }
        .onChange(of: audioMeterEnabled) { _ in
            updateStreamConfiguration()
        }
    }

    /// At least `PreviewWindow.minimumSize`. While the aspect ratio is locked, both
    /// limits are kept in that ratio, so that they can be satisfied together.
    static func minimumSize(lockedAspectRatio ratio: CGFloat) -> CGSize {
        let base = PreviewWindow.minimumSize
        guard ratio > 0 else { return base }

        return ratio > base.width / base.height
            ? CGSize(width: base.height * ratio, height: base.height)
            : CGSize(width: base.width, height: base.width / ratio)
    }

    private var minimumSize: CGSize {
        let isLocked = syncAspectRatio && captureCoordinator.isCapturing
        return Self.minimumSize(lockedAspectRatio: isLocked ? previewAspectRatio : 0)
    }

    // MARK: - View Components

    private func previewContentStack(in geometry: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            if isSelectionViewVisible {
                PreviewSelection(
                    captureCoordinator: captureCoordinator,
                    previewManager: previewManager
                )
            } else {
                PreviewCapture(
                    captureCoordinator: captureCoordinator
                )
                .overlay(previewInteractionLayer)
            }
        }
    }

    private var previewInteractionLayer: some View {
        WindowInteraction(
            editModeEnabled: $previewManager.editModeEnabled,
            isSelectionViewVisible: $isSelectionViewVisible,
            isSourceMinimized: captureCoordinator.isSourceMinimized,
            onEditModeToggle: { previewManager.editModeEnabled.toggle() },
            onSourceWindowFocus: { captureCoordinator.focusSource() },
            onSourceAction: { captureCoordinator.performSourceAction($0) },
            sourceWindowState: { await captureCoordinator.sourceWindowState() },
            teardownCapture: teardownCapture,
            onClose: onClose,
            onDuplicate: onDuplicate
        )
    }

    private var previewBackgroundLayer: some View {
        Rectangle()
            .fill(.regularMaterial)
            .opacity(isSelectionViewVisible ? 1 : 0)
    }

    private var windowConfigurationLayer: some View {
        WindowAccessor(
            aspectRatio: $previewAspectRatio,
            captureCoordinator: captureCoordinator,
            previewManager: previewManager,
            syncAspectRatio: syncAspectRatio,
            aspectAdjustsWidth: aspectAdjustsWidth,
            keepPreviewsOnTop: keepPreviewsOnTop,
            hasShadow: windowShadowEnabled,
            // The source list stays solid, to be read.
            alphaValue: isSelectionViewVisible ? 1 : windowOpacity,
            showsInMissionControl: managedByMissionControl,
            showsOnAllDesktops: assignPreviewsToAllDesktops
        )
    }

    // MARK: - Lifecycle Methods

    private func setupCapture() {
        Task {
            await previewManager.prepareSources()
        }
    }

    private func teardownCapture() {
        Task {
            logger.info("Stopping capture system")
            await captureCoordinator.stopCapture()
        }
    }

    // MARK: - State Updates

    private func updatePreviewDimensions(to newSize: CGSize?) {
        guard let size: CGSize = newSize, size.height > 0 else { return }
        let newRatio: CGFloat = size.width / size.height
        logger.debug("Updating preview dimensions: \(Int(size.width))x\(Int(size.height))")
        previewAspectRatio = newRatio
    }

    private func updateViewState() {
        if !captureCoordinator.isCapturing && closeOnCaptureStop {
            logger.info("Closing preview window on capture stop")
            onClose()
        }

        isSelectionViewVisible = !captureCoordinator.isCapturing
        updatePreviewVisibility()
        logger.debug("View state updated: selection=\(isSelectionViewVisible)")
    }

    private func updatePreviewVisibility() {
        isPreviewVisible =
            PreviewVisibility(
                hideAllPreviews: previewManager.hideAllPreviews,
                isSelectingSource: isSelectionViewVisible,
                isEditing: previewManager.editModeEnabled,
                isOverviewActive: isOverviewActive,
                hidesInactiveApplications: hideInactiveApplications,
                isSourceAppFocused: captureCoordinator.isSourceAppFocused,
                hidesFocusedWindow: hideActiveWindow,
                isSourceWindowFocused: captureCoordinator.isSourceWindowFocused
            ).isVisible
        captureCoordinator.setPreviewHidden(!isPreviewVisible)
    }

    /// After a change of frame rate or of whether audio is captured.
    private func updateStreamConfiguration() {
        logger.info("Updating the capture's frame rate and audio")
        Task {
            await captureCoordinator.updateStreamConfiguration()
        }
    }
}

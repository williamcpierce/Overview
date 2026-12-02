/*
 Preview/Views/PreviewCapture.swift
 Overview

 A capture with its overlays: focus border, title and application icon.
*/

import Defaults
import SwiftUI

struct PreviewCapture: View {
    // Dependencies
    @ObservedObject private var captureCoordinator: CaptureCoordinator

    // Window Settings
    @Default(.windowOpacity) private var windowOpacity
    @Default(.sourceIconEnabled) private var sourceIconEnabled

    init(captureCoordinator: CaptureCoordinator) {
        self.captureCoordinator = captureCoordinator
    }

    var body: some View {
        Group {
            if captureCoordinator.isPaused {
                pausedPlaceholder
            } else if captureCoordinator.frameSize != nil {
                previewContent
            } else {
                loadingPlaceholder
            }
        }
    }

    // MARK: - View Components

    private var loadingPlaceholder: some View {
        Rectangle()
            .fill(.regularMaterial)
    }

    /// At 0 FPS: the same material as the source list in place of the video, with
    /// the focus border and title as usual, and the application's icon in the
    /// middle if the user has chosen to show it.
    private var pausedPlaceholder: some View {
        Rectangle()
            .fill(.regularMaterial)
            .overlay(
                GeometryReader { preview in
                    if sourceIconEnabled,
                        let processID = captureCoordinator.selectedSource?.owningApplication?
                            .processID,
                        let icon = NSRunningApplication(processIdentifier: processID)?.icon
                    {
                        let side = max(
                            16, min(128, min(preview.size.width, preview.size.height) / 2))
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: side, height: side)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .allowsHitTesting(false)
            )
            .overlay(FocusBorderOverlay(isWindowFocused: captureCoordinator.isSourceWindowFocused))
            .overlay(
                TitleOverlay(
                    windowTitle: captureCoordinator.sourceWindowTitle,
                    applicationTitle: captureCoordinator.sourceApplicationTitle)
            )
    }

    private var previewContent: some View {
        Capture(captureCoordinator: captureCoordinator)
            .overlay(
                SourceIconOverlay(
                    processID: captureCoordinator.selectedSource?.owningApplication?.processID)
            )
            .overlay(FocusBorderOverlay(isWindowFocused: captureCoordinator.isSourceWindowFocused))
            .overlay(
                TitleOverlay(
                    windowTitle: captureCoordinator.sourceWindowTitle,
                    applicationTitle: captureCoordinator.sourceApplicationTitle)
            )
            .opacity(windowOpacity)
    }
}

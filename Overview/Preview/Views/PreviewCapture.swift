/*
 Preview/Views/PreviewCapture.swift
 Overview

 A capture with its overlays: focus border, title, application icon, audio
 meter, and whether its window is minimized.
*/

import SwiftUI

struct PreviewCapture: View {
    // Dependencies
    @ObservedObject private var captureCoordinator: CaptureCoordinator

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
    /// the same overlays as a capture.
    private var pausedPlaceholder: some View {
        Rectangle()
            .fill(.regularMaterial)
            .overlay(
                SourceIconOverlay(
                    processID: captureCoordinator.selectedSource?.owningApplication?.processID)
            )
            .overlay(
                AudioMeterOverlay(
                    captureCoordinator: captureCoordinator,
                    isSourceFocused: captureCoordinator.isSourceWindowFocused)
            )
            .overlay(FocusBorderOverlay(isWindowFocused: captureCoordinator.isSourceWindowFocused))
            .overlay(MinimizedOverlay(isMinimized: captureCoordinator.isSourceMinimized))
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
            .overlay(
                AudioMeterOverlay(
                    captureCoordinator: captureCoordinator,
                    isSourceFocused: captureCoordinator.isSourceWindowFocused)
            )
            .overlay(FocusBorderOverlay(isWindowFocused: captureCoordinator.isSourceWindowFocused))
            .overlay(MinimizedOverlay(isMinimized: captureCoordinator.isSourceMinimized))
            .overlay(
                TitleOverlay(
                    windowTitle: captureCoordinator.sourceWindowTitle,
                    applicationTitle: captureCoordinator.sourceApplicationTitle)
            )
    }
}

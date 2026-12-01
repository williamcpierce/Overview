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

    init(captureCoordinator: CaptureCoordinator) {
        self.captureCoordinator = captureCoordinator
    }

    var body: some View {
        Group {
            if captureCoordinator.frameSize != nil {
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

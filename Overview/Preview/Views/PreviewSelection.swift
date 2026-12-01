/*
 Preview/Views/PreviewSelection.swift
 Overview

 Created by William Pierce on 9/15/24.

 Provides the source window selection interface allowing users to choose
 which source window to capture and preview.
*/

import ScreenCaptureKit
import SwiftUI

struct PreviewSelection: View {
    // Dependencies
    @ObservedObject private var captureCoordinator: CaptureCoordinator
    @ObservedObject private var previewManager: PreviewManager

    // Private State
    @State private var selectedSource: SCWindow?

    init(
        captureCoordinator: CaptureCoordinator,
        previewManager: PreviewManager
    ) {
        self.captureCoordinator = captureCoordinator
        self.previewManager = previewManager
    }

    var body: some View {
        VStack {
            sourceSelectionContent
        }
    }

    // MARK: - View Components

    private var sourceSelectionContent: some View {
        VStack {
            selectionControls
                .padding()
        }
    }

    private var selectionControls: some View {
        HStack {
            SourceListView(
                selectedSource: $selectedSource,
                sources: previewManager.availableSources,
                // The picker outlives the preview, so it must not own the capture.
                onSourceSelected: { [weak captureCoordinator, previewManager] source in
                    guard let captureCoordinator, let source else { return }
                    previewManager.startSourcePreview(
                        captureCoordinator: captureCoordinator, source: source)
                }
            )
            .id(previewManager.sourceListVersion)

            refreshButton
        }
    }

    private var refreshButton: some View {
        Button(action: refreshSourceList) {
            Image(systemName: "arrow.clockwise")
        }
    }

    // MARK: - Actions

    private func refreshSourceList() {
        Task {
            await previewManager.updateAvailableSources()
        }
    }
}

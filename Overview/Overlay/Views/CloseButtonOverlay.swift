/*
 Overlay/Views/CloseButtonOverlay.swift
 Overview

 The close button shown on a preview in edit mode or while choosing a source.
*/

import SwiftUI

struct CloseButtonOverlay: View {
    // Dependencies
    private let logger = AppLogger.interface

    // Public Properties
    let isEditModeEnabled: Bool
    let isSelectionViewVisible: Bool
    let teardownCapture: () async -> Void
    let onClose: () -> Void

    var body: some View {
        Group {
            if isEditModeEnabled || isSelectionViewVisible {
                VStack {
                    HStack {
                        Spacer()
                        closeButton
                    }
                    .padding(8)
                    Spacer()
                }
            }
        }
    }

    // MARK: - Private Views

    private var closeButton: some View {
        Button(action: handleClose) {
            Image(systemName: "xmark.circle.fill")
                .foregroundColor(.secondary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func handleClose() {
        logger.debug("Close button clicked, initiating window closure")
        Task {
            await teardownCapture()
            onClose()
        }
    }
}

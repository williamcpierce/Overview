/*
 Window/Services/WindowAspectService.swift
 Overview

 Created by William Pierce on 1/13/25.

 Manages window aspect ratio calculations and adjustments.
*/

import AppKit

final class WindowAspectService {
    // Constants
    private struct Constants {
        static let minHeightDifference: CGFloat = 1.0
    }

    // Dependencies
    private let logger = AppLogger.interface

    func synchronizeAspectRatio(
        for window: NSWindow,
        aspectRatio: CGFloat,
        isCapturing: Bool,
        isEnabled: Bool,
        adjustsWidth: Bool = false
    ) {
        guard isEnabled, isCapturing, aspectRatio != 0 else {
            // Setting resize increments clears any earlier aspect ratio lock.
            window.resizeIncrements = NSSize(width: 1, height: 1)
            return
        }

        if let adjustedSize: NSSize = calculateAdjustedSize(
            for: window,
            aspectRatio: aspectRatio,
            adjustsWidth: adjustsWidth
        ) {
            window.setContentSize(adjustedSize)
            logger.info("Window resized: \\(Int(adjustedSize.width))x\\(Int(adjustedSize.height))")
        }

        window.contentAspectRatio = NSSize(width: aspectRatio, height: 1)
    }

    // MARK: - Private Methods

    private func calculateAdjustedSize(
        for window: NSWindow,
        aspectRatio: CGFloat,
        adjustsWidth: Bool
    ) -> NSSize? {
        let windowWidth: CGFloat = window.frame.width
        let windowHeight: CGFloat = window.frame.height
        if adjustsWidth {
            let desiredWidth: CGFloat = windowHeight * aspectRatio
            guard abs(windowWidth - desiredWidth) > Constants.minHeightDifference else {
                return nil
            }
            return NSSize(width: desiredWidth, height: windowHeight)
        }

        let desiredHeight: CGFloat = windowWidth / aspectRatio

        let heightDifference: CGFloat = abs(windowHeight - desiredHeight)
        guard heightDifference > Constants.minHeightDifference else { return nil }

        return NSSize(width: windowWidth, height: desiredHeight)
    }
}

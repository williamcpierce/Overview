/*
 Window/Services/WindowPositionService.swift
 Overview

 Where a new preview opens: centered, each one a little offset from the last.
*/

import AppKit

final class WindowPositionService {
    // Constants
    private struct Constants {
        static let cascadeOffset: CGFloat = 25
        static let fallbackPosition: CGFloat = 100
    }

    // Dependencies
    private let logger = AppLogger.interface

    func createDefaultFrame(
        defaultWidth: CGFloat,
        defaultHeight: CGFloat,
        windowCount: Int
    ) -> NSRect {
        guard let screen = NSScreen.main else {
            logger.warning("No main screen detected, using fallback dimensions")
            return createFallbackFrame(defaultWidth: defaultWidth, defaultHeight: defaultHeight)
        }

        return calculateCenteredFrame(
            in: screen.visibleFrame,
            defaultWidth: defaultWidth,
            defaultHeight: defaultHeight,
            windowCount: windowCount
        )
    }

    // MARK: - Private Methods

    private func createFallbackFrame(defaultWidth: CGFloat, defaultHeight: CGFloat) -> NSRect {
        let frame = NSRect(
            x: Constants.fallbackPosition,
            y: Constants.fallbackPosition,
            width: max(defaultWidth, PreviewWindow.minimumSize.width),
            height: max(defaultHeight, PreviewWindow.minimumSize.height)
        )

        logger.debug("Created fallback frame: \(frame.size.width)x\(frame.size.height)")
        return frame
    }

    private func calculateCenteredFrame(
        in visibleFrame: NSRect,
        defaultWidth: CGFloat,
        defaultHeight: CGFloat,
        windowCount: Int
    ) -> NSRect {
        let width: CGFloat = max(defaultWidth, PreviewWindow.minimumSize.width)
        let height: CGFloat = max(defaultHeight, PreviewWindow.minimumSize.height)

        let centerX: CGFloat = visibleFrame.minX + (visibleFrame.width - width) / 2
        let centerY: CGFloat = visibleFrame.minY + (visibleFrame.height - height) / 2

        let offset: CGFloat = CGFloat(windowCount) * Constants.cascadeOffset

        let frame = NSRect(
            x: centerX + offset,
            y: centerY - offset,
            width: width,
            height: height
        )

        return frame.ensureOnScreen()
    }
}

/*
 Window/Services/WindowStorageService.swift
 Overview

 Manages persistence and restoration of window information.
*/

import Defaults
import SwiftUI

final class WindowStorageService {
    // Dependencies
    private let logger = AppLogger.interface

    /// Installed by the window manager: the source shown by a preview window.
    var sourceOfWindow: (NSWindow) -> SavedSource? = { _ in nil }

    // MARK: - Public Methods

    func storeWindows() {
        do {
            let windows = collectWindows()
            try saveWindows(windows)
            logger.info("Successfully saved \(windows.count) windows")
        } catch {
            logger.logError(error, context: "Failed to save windows")
        }
    }

    func collectWindows() -> [SavedWindow] {
        NSApplication.shared.windows.compactMap { window in
            guard window.contentView?.ancestorOrSelf(ofType: NSHostingView<PreviewView>.self) != nil
            else {
                return nil
            }
            return SavedWindow(frame: window.frame, source: sourceOfWindow(window))
        }
    }

    func restoreWindows(using createWindow: (SavedWindow) -> Void) {
        do {
            let windows = try loadWindows()
            windows.forEach { window in
                createWindow(window)
            }
            logger.info("Successfully restored \(windows.count) windows")
        } catch {
            logger.logError(error, context: "Window restoration failed")
        }
    }

    func applyWindows(_ windows: [SavedWindow], using handler: (SavedWindow) -> Void) {
        windows.forEach { window in
            handler(window)
        }
        logger.info("Successfully applied \(windows.count) windows")
    }

    // MARK: - Private Methods

    private func saveWindows(_ windows: [SavedWindow]) throws {
        do {
            let encodedWindows = try JSONEncoder().encode(windows)
            Defaults[.storedWindows] = encodedWindows
            logger.debug("Saved \(windows.count) windows to user defaults")
        } catch {
            logger.error("Window encoding failed: \(error.localizedDescription)")
            throw WindowStorageError.encodingFailed
        }
    }

    private func loadWindows() throws -> [SavedWindow] {
        guard let data = Defaults[.storedWindows] else {
            logger.debug("No stored windows found")
            throw WindowStorageError.noDataFound
        }

        do {
            let windows = try JSONDecoder().decode([SavedWindow].self, from: data)
            return windows
        } catch let error as WindowStorageError {
            throw error
        } catch {
            logger.error("Window decoding failed: \(error.localizedDescription)")
            throw WindowStorageError.decodingFailed
        }
    }
}

// MARK: - Window Storage Error

enum WindowStorageError: LocalizedError {
    case encodingFailed
    case decodingFailed
    case noDataFound

    var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "Failed to encode windows"
        case .decodingFailed:
            return "Failed to decode stored windows"
        case .noDataFound:
            return "No stored window data found"
        }
    }
}

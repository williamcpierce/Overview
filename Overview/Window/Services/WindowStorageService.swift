/*
 Window/Services/WindowStorageService.swift
 Overview

 Saving the open previews on quit and reading them back, and collecting them
 for layouts.
*/

import Defaults
import SwiftUI

final class WindowStorageService {
    // Dependencies
    private let logger = AppLogger.interface

    /// Installed by the window manager: the source shown by a preview window.
    var sourceOfWindow: (NSWindow) -> SavedSource? = { _ in nil }

    /// Installed by the window manager: the open previews, so that one being
    /// closed is not saved. Without a manager, every window showing a preview.
    var previewWindows: () -> [NSWindow] = { WindowStorageService.windowsShowingPreviews() }

    static func windowsShowingPreviews() -> [NSWindow] {
        NSApplication.shared.windows.filter {
            $0.contentView?.ancestorOrSelf(ofType: NSHostingView<PreviewView>.self) != nil
        }
    }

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
        previewWindows().map { window in
            SavedWindow(frame: window.frame, source: sourceOfWindow(window))
        }
    }

    /// The windows saved on quit. Saved data that cannot be read is kept aside by
    /// `StoredJSON`, so that saving on the next quit does not destroy it.
    func savedWindows() -> [SavedWindow] {
        guard let windows = StoredJSON.load([SavedWindow].self, from: .storedWindows) else {
            logger.info("No saved windows to restore")
            return []
        }
        return windows
    }

    // MARK: - Private Methods

    private func saveWindows(_ windows: [SavedWindow]) throws {
        Defaults[.storedWindows] = try JSONEncoder().encode(windows)
        logger.debug("Saved \(windows.count) windows to user defaults")
    }
}

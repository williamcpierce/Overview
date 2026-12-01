/*
 OverviewAppDelegate.swift
 Overview

 Created by William Pierce on 9/15/24.

 The application delegate managing global state coordination and window management.
*/

import Sparkle
import SwiftUI

@MainActor
final class OverviewAppDelegate: NSObject, NSApplicationDelegate {
    // Dependencies
    let logger = AppLogger.interface
    let updateManager: UpdateManager
    let permissionManager: PermissionManager
    let layoutManager: LayoutManager!
    let settingsManager: SettingsManager
    let sourceManager: SourceManager
    let previewManager: PreviewManager
    let shortcutManager: ShortcutManager
    var windowManager: WindowManager!

    override init() {
        updateManager = UpdateManager()
        permissionManager = PermissionManager()
        layoutManager = LayoutManager()

        sourceManager = SourceManager(
            permissionManager: permissionManager
        )
        previewManager = PreviewManager(
            sourceManager: sourceManager,
            permissionManager: permissionManager
        )
        shortcutManager = ShortcutManager(
            sourceManager: sourceManager,
            previewManager: previewManager
        )
        settingsManager = SettingsManager(
            updateManager: updateManager,
            layoutManager: layoutManager,
            shortcutManager: shortcutManager
        )

        super.init()

        windowManager = WindowManager(
            previewManager: previewManager,
            sourceManager: sourceManager,
            permissionManager: permissionManager,
            layoutManager: layoutManager
        )

        shortcutManager.cycleTargets = { [weak self] in
            self?.windowManager.cycleTargets() ?? []
        }

        setupObservers()
    }

    // MARK: - Lifecycle Methods

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.debug("Application finished launching")
        NSApp.setActivationPolicy(.accessory)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(settingsWindowWillClose),
            name: NSWindow.willCloseNotification,
            object: nil
        )

        Task {
            do {
                try await permissionManager.ensurePermission()
                windowManager.handleWindowsOnLaunch()
                logger.info("Application initialization completed")
            } catch {
                logger.logError(error, context: "Failed to ensure permissions during launch")
                windowManager.handleWindowsWhenPermitted()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        logger.debug("Application preparing to terminate")
        windowManager.handleWindowsOnQuit()
    }

    // MARK: - Private Methods

    /// In addition to the delegate method, so that window positions are saved even
    /// if that is not delivered. Saving twice is harmless.
    private func setupObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationWillTerminate),
            name: NSApplication.willTerminateNotification,
            object: nil
        )
    }

    @objc private func settingsWindowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window.isSettingsWindow
        else { return }

        let hasOpenSettingsWindows: Bool = NSApp.windows.contains {
            $0.isSettingsWindow && $0 != window
        }
        if !hasOpenSettingsWindows {
            NSApp.setActivationPolicy(.accessory)
            logger.debug("Last settings window closing, hiding Dock icon")
        }
    }
}

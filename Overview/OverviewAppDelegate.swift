/*
 OverviewAppDelegate.swift
 Overview

 Creates the managers and connects them, and handles launch, quit and the
 settings window closing.
*/

import Combine
import Defaults
import Sparkle
import SwiftUI

@MainActor
final class OverviewAppDelegate: NSObject, NSApplicationDelegate {
    // Dependencies
    let logger = AppLogger.interface
    let updateManager: UpdateManager
    let permissionManager: PermissionManager
    let layoutManager: LayoutManager
    let settingsManager: SettingsManager
    let sourceManager: SourceManager
    let previewManager: PreviewManager
    let shortcutManager: ShortcutManager
    let windowManager: WindowManager
    private var showInDockObserver: AnyCancellable?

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
            layoutManager: layoutManager,
            shortcutManager: shortcutManager
        )
        windowManager = WindowManager(
            previewManager: previewManager,
            sourceManager: sourceManager,
            permissionManager: permissionManager,
            layoutManager: layoutManager
        )

        super.init()

        shortcutManager.cycleTargets = { [weak self] in
            self?.windowManager.cycleTargets() ?? []
        }
        sourceManager.previewedSources = { [weak self] in
            self?.windowManager.previewedSources() ?? []
        }
        AccessibilityPermission.limitMessagingTime()

        setupObservers()
    }

    // MARK: - Lifecycle Methods

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.debug("Application finished launching")
        applyActivationPolicy()

        // Follows the setting while the app runs. While a settings window is open,
        // Overview stays in the Dock whatever the setting.
        showInDockObserver = Defaults.publisher(.showInDock, options: [])
            .sink { [weak self] _ in
                Task { @MainActor in self?.applyActivationPolicy() }
            }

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
            applyActivationPolicy(settingsWindowOpen: false)
            logger.debug("Last settings window closing, updating Dock icon")
        }
    }

    /// Shows Overview in the Dock and app switcher when the user keeps it there, or
    /// while a settings window is open; otherwise it is a menu bar app only.
    private func applyActivationPolicy(settingsWindowOpen: Bool? = nil) {
        let settingsOpen: Bool =
            settingsWindowOpen ?? NSApp.windows.contains { $0.isSettingsWindow && $0.isVisible }
        NSApp.setActivationPolicy(Defaults[.showInDock] || settingsOpen ? .regular : .accessory)
    }
}

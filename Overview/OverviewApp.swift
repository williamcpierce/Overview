/*
 OverviewApp.swift
 Overview

 The main application entry point, managing global state and window coordination
 through the app delegate and window service.
*/

import KeyboardShortcuts
import SwiftUI

@main
struct OverviewApp: App {
    // Dependencies
    @NSApplicationDelegateAdaptor(OverviewAppDelegate.self) var appDelegate
    private let logger = AppLogger.interface

    var body: some Scene {
        MenuBarExtra {
            menuContent
        } label: {
            MenuBarIcon(previewManager: appDelegate.previewManager)
        }

        Settings {
            SettingsView(
                sourceManager: appDelegate.sourceManager,
                settingsManager: appDelegate.settingsManager,
                updateManager: appDelegate.updateManager,
                windowManager: appDelegate.windowManager,
                layoutManager: appDelegate.layoutManager,
                shortcutManager: appDelegate.shortcutManager
            )
        }
        .commands {
            commandGroup
        }
    }

    // MARK: - Menu Components

    private var menuContent: some View {
        Group {
            newWindowButton
            Divider()
            editModeButton
            hidePreviewsButton
            layoutMenu
            Divider()
            settingsButton
            supportButton
            helpMenu
            Divider()
            quitButton
        }
    }

    private var newWindowButton: some View {
        Button("New Window") {
            newWindow(context: "menu bar")
        }
        .keyboardShortcut("n")
    }

    private var editModeButton: some View {
        EditModeButton(previewManager: appDelegate.previewManager)
    }

    private var hidePreviewsButton: some View {
        HidePreviewsButton(previewManager: appDelegate.previewManager)
    }

    private var settingsButton: some View {
        Group {
            if #available(macOS 14.0, *) {
                SettingsButton()
            } else {
                Button("Settings...") {
                    Self.prepareForSettings()
                    NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                }
                .keyboardShortcut(",")
            }
        }
    }

    /// Shows Overview in the Dock and the app switcher while Settings is open, and
    /// brings it forward so that the window opens in front. The app delegate hides
    /// it again when the last settings window closes.
    ///
    /// Only when Settings is chosen: this used to run when the menu appeared, so
    /// opening the menu alone put Overview in the app switcher until a settings
    /// window next closed (issue #420).
    static func prepareForSettings() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// `SettingsLink` takes no action of its own, so on macOS 14 and later the
    /// settings window is opened through the environment instead.
    @available(macOS 14.0, *)
    private struct SettingsButton: View {
        @Environment(\.openSettings) private var openSettings

        var body: some View {
            Button("Settings...") {
                OverviewApp.prepareForSettings()
                openSettings()
            }
            .keyboardShortcut(",")
        }
    }

    private var supportButton: some View {
        Button("Support Overview") {
            open(Link.support)
        }
    }

    private var quitButton: some View {
        Button("Quit Overview") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    // MARK: - Layout Menu

    private var layoutMenu: some View {
        Menu("Apply Layout") {
            LayoutMenuContent(
                layoutManager: appDelegate.layoutManager, windowManager: appDelegate.windowManager)
        }
    }

    private struct LayoutMenuContent: View {
        @ObservedObject var layoutManager: LayoutManager
        @ObservedObject var windowManager: WindowManager

        var body: some View {
            if layoutManager.layouts.isEmpty {
                Text("No layouts saved")
                    .foregroundColor(.secondary)
            } else {
                ForEach(layoutManager.layouts) { layout in
                    Button {
                        windowManager.applyLayout(layout)
                    } label: {
                        Text(layout.name)
                    }
                }
            }
        }
    }

    // MARK: - Help Menu

    private var helpMenu: some View {
        Menu("Help") {
            Button {
                open(Link.discord)
            } label: {
                Image(systemName: CompatibleSymbol.chat.name)
                Text("Join Discord")
            }

            Button {
                open(Link.bugReport)
            } label: {
                Image(systemName: "exclamationmark.triangle.fill")
                Text("Report Bug")
            }

            Button {
                open(Link.featureRequest)
            } label: {
                Image(systemName: "lightbulb.fill")
                Text("Request Feature")
            }

            Divider()

            versionText
            updateButton

            Divider()

            Button("Diagnostic Report...") {
                generateDiagnosticReport()
            }
            Button("Restart") {
                restartApp()
            }.keyboardShortcut("r")
        }
    }

    // MARK: - Version and Update Components

    private var versionText: some View {
        Group {
            if let version: String = appVersion {
                Text("Version \(version)")
            }
        }
    }

    private var updateButton: some View {
        Button("Check for Updates...") {
            appDelegate.updateManager.checkForUpdates()
        }
    }

    // MARK: - Command Group

    private var commandGroup: some Commands {
        Group {
            CommandGroup(before: .newItem) {
                Button("New Window") {
                    newWindow(context: "file menu")
                }
                .keyboardShortcut("n", modifiers: .command)
            }

            CommandMenu("Edit") {
                Button("Toggle Edit Mode") {
                    toggleEditMode()
                }
                .keyboardShortcut("e", modifiers: .command)
            }
        }
    }

    // MARK: - External Resource Actions

    private enum Link {
        static let discord = "https://discord.gg/ekKMnejQbA"
        static let bugReport = "https://github.com/williamcpierce/Overview/issues/new?labels=bug"
        static let featureRequest =
            "https://github.com/williamcpierce/Overview/discussions/categories/ideas"
        static let support = "https://williampierce.io/overview/#support"
    }

    private func open(_ link: String) {
        if let url = URL(string: link) {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Utility Methods

    private func newWindow(context: String) {
        Task { @MainActor in
            do {
                try appDelegate.windowManager.createWindow()
            } catch {
                logger.logError(error, context: "Failed to create window from \(context)")
            }
        }
    }

    private func toggleEditMode() {
        Task { @MainActor in
            appDelegate.previewManager.editModeEnabled.toggle()
        }
    }

    private var appVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    // MARK: - Menu Bar Icon

    struct MenuBarIcon: View {
        @ObservedObject var previewManager: PreviewManager

        var body: some View {
            Image(systemName: previewManager.menuBarSymbol)
        }
    }

    // MARK: - Button Views

    struct HidePreviewsButton: View {
        @ObservedObject var previewManager: PreviewManager

        var body: some View {
            Button(previewManager.hideAllPreviews ? "✓ Hide All Previews" : "Hide All Previews") {
                previewManager.hideAllPreviews.toggle()
            }
            // Shows the keys set in Settings > Shortcuts, and follows changes to them.
            .globalKeyboardShortcut(.toggleHideAllPreviews)
        }
    }

    struct EditModeButton: View {
        @ObservedObject var previewManager: PreviewManager

        var body: some View {
            Button(previewManager.editModeEnabled ? "✓ Edit Mode" : "Edit Mode") {
                previewManager.editModeEnabled.toggle()
            }
            .keyboardShortcut("e")
        }
    }

    // MARK: - Diagnostic and Maintenance Methods

    private func generateDiagnosticReport() {
        Task { @MainActor in
            guard confirmDiagnosticReport() else { return }
            do {
                let report = try await appDelegate.settingsManager.generateDiagnosticReport()
                let fileURL = try await appDelegate.settingsManager.saveDiagnosticReport(report)

                NSWorkspace.shared.selectFile(fileURL.path, inFileViewerRootedAtPath: "")
                logger.info("Diagnostic report generated and saved successfully")
            } catch {
                logger.logError(error, context: "Failed to generate diagnostic report")

                let alert = NSAlert()
                alert.messageText = "Failed to Generate Report"
                alert.informativeText = error.localizedDescription
                alert.alertStyle = .warning
                alert.addButton(withTitle: "OK")
                alert.window.level = Self.alertLevel
                alert.runModal()
            }
        }
    }

    /// The report holds window titles, which can be personal, so say so before
    /// it is written and shown in Finder.
    @MainActor
    private func confirmDiagnosticReport() -> Bool {
        let alert = NSAlert()
        alert.messageText = "Create a Diagnostic Report?"
        alert.informativeText = DiagnosticService.privacyNotice
        alert.addButton(withTitle: "Create Report")
        alert.addButton(withTitle: "Cancel")
        alert.window.level = Self.alertLevel
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Above the previews, which can cover ordinary alerts.
    private static let alertLevel: NSWindow.Level = .statusBar + 2

    /// Opens Overview again once this copy has quit, so that the two never run at
    /// once: both would hold the global shortcuts, and the new one could read the
    /// open previews before this one has saved them.
    @MainActor
    private func restartApp() {
        logger.debug("Initiating application restart")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", Self.relaunchScript, "relaunch",
            String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath,
        ]

        do {
            try process.run()
            NSApplication.shared.terminate(nil)
        } catch {
            logger.logError(error, context: "Failed to restart application")
        }
    }

    /// Waits for the process given as `$1` to end, then opens the app at `$2`.
    static let relaunchScript =
        "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.1; done; /usr/bin/open \"$2\""
}

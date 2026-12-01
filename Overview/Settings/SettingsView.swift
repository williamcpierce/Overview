/*
 Settings/SettingsView.swift
 Overview

 Provides the main settings interface for the application, organizing configuration
 options into logical tab groups for general settings, window behavior, performance,
 shortcut, and filtering options.
*/

import Sparkle
import SwiftUI

struct SettingsView: View {
    // Dependencies
    // Not observed here: each tab observes what it shows. Observing the source
    // manager would redraw every tab whenever another application is focused.
    let sourceManager: SourceManager
    let settingsManager: SettingsManager
    let updateManager: UpdateManager
    let windowManager: WindowManager
    let layoutManager: LayoutManager
    let shortcutManager: ShortcutManager

    init(
        sourceManager: SourceManager,
        settingsManager: SettingsManager,
        updateManager: UpdateManager,
        windowManager: WindowManager,
        layoutManager: LayoutManager,
        shortcutManager: ShortcutManager
    ) {
        self.sourceManager = sourceManager
        self.settingsManager = settingsManager
        self.updateManager = updateManager
        self.windowManager = windowManager
        self.layoutManager = layoutManager
        self.shortcutManager = shortcutManager
    }

    var body: some View {
        TabView {
            PreviewSettingsTab()
                .tabItem { Label("Previews", systemImage: "record.circle") }
                .scrollDisabled(true)

            WindowSettingsTab()
                .tabItem { Label("Windows", systemImage: "macwindow") }
                .scrollDisabled(true)

            OverlaySettingsTab()
                .tabItem { Label("Overlays", systemImage: "square.2.layers.3d.bottom.filled") }
                .scrollDisabled(true)

            LayoutSettingsTab(windowManager: windowManager, layoutManager: layoutManager)
                .tabItem { Label("Layouts", systemImage: "rectangle.3.offgrid.fill") }
                .frame(minHeight: 288, maxHeight: 504)

            ShortcutSettingsTab(shortcutManager: shortcutManager, sourceManager: sourceManager)
                .tabItem { Label("Shortcuts", systemImage: "command.square.fill") }
                .frame(minHeight: 288, maxHeight: 504)

            SourceSettingsTab()
                .tabItem { Label("Sources", systemImage: CompatibleSymbol.sources.name) }
                .frame(minHeight: 288, maxHeight: 504)

            UpdateSettingsTab(updateManager: updateManager)
                .tabItem { Label("Updates", systemImage: "arrow.clockwise.circle.fill") }
                .scrollDisabled(true)
        }
        .background(.ultraThickMaterial)
        .safeAreaInset(edge: .bottom) {
            VStack {
                Divider()
                ResetSettingsButton(settingsManager: settingsManager)
            }
            .padding(.bottom, 8)
            .background(.regularMaterial)
        }
        .frame(width: 432)
        .fixedSize()

        // MARK: - Settings Window Level

        .onAppear {
            if let settingsWindow = NSApp.windows.first(where: \.isSettingsWindow) {
                Self.configure(settingsWindow)
                ColorPanelPlacement.place(NSColorPanel.shared, beside: settingsWindow)
            }
        }
    }

    /// Above the previews, which would otherwise cover it.
    ///
    /// Settings moves to the desktop in use when Overview becomes active, rather than
    /// macOS switching to the desktop where it opened: leaving Mission Control over
    /// a full screen application did that while Settings was open (issue #238).
    static func configure(_ window: NSWindow) {
        window.level = .statusBar + 2
        window.collectionBehavior = [.managed, .moveToActiveSpace]
    }
}

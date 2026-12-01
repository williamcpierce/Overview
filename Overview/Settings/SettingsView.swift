/*
 Settings/SettingsView.swift
 Overview

 The settings window: its tabs, the Reset All Settings button, and the window's
 level, desktop behavior and colors.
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

    // Private State
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            GeneralSettingsTab(updateManager: updateManager)
                .scrollDisabled(true)
                .settingsPane()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(0)

            PreviewSettingsTab()
                .scrollDisabled(true)
                .settingsPane()
                .tabItem { Label("Captures", systemImage: "record.circle") }
                .tag(1)

            WindowSettingsTab()
                .scrollDisabled(true)
                .settingsPane()
                .tabItem { Label("Windows", systemImage: "macwindow") }
                .tag(2)

            OverlaySettingsTab()
                .scrollDisabled(true)
                .settingsPane()
                .tabItem { Label("Overlays", systemImage: "square.2.layers.3d.bottom.filled") }
                .tag(3)

            LayoutSettingsTab(windowManager: windowManager, layoutManager: layoutManager)
                .frame(minHeight: Self.layoutsHeight, maxHeight: Self.maximumListHeight)
                .settingsPane()
                .tabItem { Label("Layouts", systemImage: "rectangle.3.offgrid.fill") }
                .tag(4)

            ShortcutSettingsTab(shortcutManager: shortcutManager, sourceManager: sourceManager)
                .frame(minHeight: Self.shortcutsHeight, maxHeight: Self.maximumListHeight)
                .settingsPane()
                .tabItem { Label("Shortcuts", systemImage: "command.square.fill") }
                .tag(5)

            SourceSettingsTab()
                .frame(minHeight: Self.sourcesHeight, maxHeight: Self.maximumListHeight)
                .settingsPane()
                .tabItem { Label("Sources", systemImage: CompatibleSymbol.sources.name) }
                .tag(6)
        }
        // No spacing: a gap there would show the window behind.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack {
                Divider()
                ResetSettingsButton(settingsManager: settingsManager)
            }
            .padding(.bottom, 8)
            .background(Color(nsColor: Self.paneColor), ignoresSafeAreaEdges: [])
        }
        .frame(width: 432)
        .fixedSize()
        .onAppear { configureSettingsWindow(placingColorPanel: true) }
        // SwiftUI may set the window up again when it changes tab.
        .onChange(of: selectedTab) { _ in configureSettingsWindow(placingColorPanel: false) }
    }

    private func configureSettingsWindow(placingColorPanel: Bool) {
        guard let settingsWindow = NSApp.windows.first(where: \.isSettingsWindow) else { return }
        Self.configure(settingsWindow)
        if placingColorPanel {
            ColorPanelPlacement.place(NSColorPanel.shared, beside: settingsWindow)
        }
    }

    /// The background behind the sections, different from the tab bar's. In light
    /// mode a light gray, as settings windows were before macOS 26 made them white
    /// like the bar; in dark mode the window color, darker than the bar.
    static let paneColor = NSColor(name: "SettingsPane") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? .windowBackgroundColor : NSColor(white: 0.925, alpha: 1)
    }

    // Tabs with lists scroll, so they have no height of their own. Each opens tall
    // enough for its content with nothing added; a test checks these.
    static let layoutsHeight: CGFloat = 307
    static let shortcutsHeight: CGFloat = 437
    static let sourcesHeight: CGFloat = 522
    static let maximumListHeight: CGFloat = 640

    /// Above the previews, which would otherwise cover it.
    ///
    /// Settings moves to the desktop in use when Overview becomes active, rather than
    /// macOS switching to the desktop where it opened: leaving Mission Control over
    /// a full screen application did that while Settings was open (issue #238).
    ///
    /// The tab bar draws its own background. SwiftUI leaves it see-through, so it
    /// showed whatever was behind it and looked the same as the content.
    ///
    /// The window behind the content is the pane's color too. In light mode it
    /// is white, and showed as a white bar wherever the pane left a gap.
    static func configure(_ window: NSWindow) {
        window.level = .statusBar + 2
        window.titlebarAppearsTransparent = false
        window.backgroundColor = paneColor
        window.titlebarSeparatorStyle = .line
        window.collectionBehavior = [.managed, .moveToActiveSpace]
    }
}

extension View {
    /// The content of a settings tab, on the pane background. The background stops
    /// at the tab bar, so that the bar keeps its own.
    func settingsPane() -> some View {
        scrollContentBackground(.hidden)
            .background(Color(nsColor: SettingsView.paneColor), ignoresSafeAreaEdges: [])
    }
}

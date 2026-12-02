/*
 Update/Settings/UpdateSettingsSection.swift
 Overview
*/

import Defaults
import Sparkle
import SwiftUI

/// Shown in the General tab.
struct UpdateSettingsSection: View {
    // Dependencies
    @ObservedObject private var updateManager: UpdateManager

    // Private State
    @State private var automaticallyChecksForUpdates: Bool
    @State private var automaticallyDownloadsUpdates: Bool

    init(updateManager: UpdateManager) {
        self.updateManager = updateManager
        self.automaticallyChecksForUpdates = updateManager.updater.automaticallyChecksForUpdates
        self.automaticallyDownloadsUpdates = updateManager.updater.automaticallyDownloadsUpdates
    }

    var body: some View {
        Section {
            SettingsSectionHeader(title: "Software Updates", info: .updates)

            Toggle("Automatically check for updates", isOn: $automaticallyChecksForUpdates)
                .onChange(of: automaticallyChecksForUpdates) { newValue in
                    updateManager.updater.automaticallyChecksForUpdates = newValue
                }

            Toggle("Automatically download updates", isOn: downloadToggleState)
                .disabled(!automaticallyChecksForUpdates)
                .onChange(of: automaticallyDownloadsUpdates) { newValue in
                    updateManager.updater.automaticallyDownloadsUpdates = newValue
                }

            Defaults.Toggle("Include beta updates", key: .enableBetaUpdates)

            HStack {
                Spacer()
                Button("Check Now") {
                    updateManager.checkForUpdates()
                }
                .disabled(!updateManager.canCheckForUpdates)
            }
        }
    }

    /// Automatic downloads only happen while checking is on, so the toggle shows off otherwise.
    static func downloadToggleIsOn(checks: Bool, downloads: Bool) -> Bool {
        checks && downloads
    }

    // Shows off while checking is disabled, without discarding the saved choice.
    private var downloadToggleState: Binding<Bool> {
        Binding(
            get: {
                Self.downloadToggleIsOn(
                    checks: automaticallyChecksForUpdates, downloads: automaticallyDownloadsUpdates)
            },
            set: { automaticallyDownloadsUpdates = $0 }
        )
    }
}

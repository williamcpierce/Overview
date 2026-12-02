/*
 Settings/GeneralSettingsTab.swift
 Overview

 The first settings tab: starting Overview, restoring previews, and updating.
*/

import Defaults
import SwiftUI

struct GeneralSettingsTab: View {
    // Dependencies
    let updateManager: UpdateManager

    var body: some View {
        Form {
            Section {
                SettingsSectionHeader(title: "Login and Dock", info: .loginAndDock)

                LaunchAtLoginToggle()
                Defaults.Toggle("Keep Overview in the Dock and app switcher", key: .showInDock)
            }

            LaunchSettingsSection()
            UpdateSettingsSection(updateManager: updateManager)
        }
        .formStyle(.grouped)
    }
}

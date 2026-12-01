/*
 Settings/GeneralSettingsTab.swift
 Overview

 The first settings tab: starting, quitting and updating Overview.
*/

import SwiftUI

struct GeneralSettingsTab: View {
    // Dependencies
    let updateManager: UpdateManager

    var body: some View {
        Form {
            LaunchSettingsSection()
            UpdateSettingsSection(updateManager: updateManager)
        }
        .formStyle(.grouped)
    }
}

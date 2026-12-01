/*
 Window/Settings/LaunchSettingsSection.swift
 Overview

 What happens when Overview starts and quits. Shown in the General tab.
*/

import Defaults
import SwiftUI

struct LaunchSettingsSection: View {
    var body: some View {
        Section {
            SettingsSectionHeader(title: "Launch and Quit", info: .launchAndQuit)

            LaunchAtLoginToggle()
            Defaults.Toggle("Save previews on quit", key: .saveWindowsOnQuit)
            Defaults.Toggle("Restore previews on launch", key: .restoreWindowsOnLaunch)
            Defaults.Toggle("Reopen each preview's window", key: .rememberPreviewSources)
            Defaults.Toggle("Open a preview if none are restored", key: .createOnLaunch)
            Defaults.Toggle("Keep Overview in the Dock and app switcher", key: .showInDock)
        }
    }
}

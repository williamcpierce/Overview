/*
 Window/Settings/LaunchSettingsSection.swift
 Overview

 Which previews open when Overview starts. Shown in the General tab.
*/

import Defaults
import SwiftUI

struct LaunchSettingsSection: View {
    var body: some View {
        Section {
            SettingsSectionHeader(title: "Restoring Previews", info: .restoringPreviews)

            Defaults.Toggle("Save previews on quit", key: .saveWindowsOnQuit)
            Defaults.Toggle("Restore previews on launch", key: .restoreWindowsOnLaunch)
            Defaults.Toggle("Reopen each preview's window", key: .rememberPreviewSources)
            Defaults.Toggle("Open a preview if none are restored", key: .createOnLaunch)
        }
    }
}

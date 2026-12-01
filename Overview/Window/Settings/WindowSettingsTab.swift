/*
 Window/Settings/WindowSettingsTab.swift
 Overview

 The Windows tab: how previews look, their size, where they are shown and when
 they hide.
*/

import Defaults
import SwiftUI

struct WindowSettingsTab: View {
    // Window Settings
    @Default(.windowOpacity) private var windowOpacity
    @Default(.defaultWindowWidth) private var defaultWindowWidth
    @Default(.defaultWindowHeight) private var defaultWindowHeight
    @Default(.syncAspectRatio) private var syncAspectRatio

    var body: some View {
        Form {
            Section {
                SettingsSectionHeader(title: "Appearance", info: .windowAppearance)

                OpacityRow(label: "Opacity", value: $windowOpacity)
                Defaults.Toggle("Shadows", key: .windowShadowEnabled)
            }

            Section {
                SettingsSectionHeader(title: "Size", info: .windowSize)

                PointsRow(label: "New previews") {
                    Text("Width")
                        .foregroundColor(.secondary)
                    PointsField(name: "Width", value: $defaultWindowWidth, minimum: 100)
                        .padding(.trailing, 8)
                    Text("Height")
                        .foregroundColor(.secondary)
                    PointsField(name: "Height", value: $defaultWindowHeight, minimum: 50)
                }
                Defaults.Toggle("Synchronize aspect ratio", key: .syncAspectRatio)
                if syncAspectRatio {
                    Defaults.Toggle("Adjust width instead of height", key: .aspectAdjustsWidth)
                }
            }

            Section {
                SettingsSectionHeader(title: "Placement", info: .windowVisibility)

                Defaults.Toggle("Keep previews on top", key: .keepPreviewsOnTop)
                Defaults.Toggle("Show on all desktops", key: .assignPreviewsToAllDesktops)
                Defaults.Toggle("Show in Mission Control", key: .managedByMissionControl)
            }

            Section {
                SettingsSectionHeader(title: "Hiding", info: .previewHiding)

                Defaults.Toggle(
                    "Hide previews of inactive applications", key: .hideInactiveApplications)
                Defaults.Toggle("Hide the focused window's preview", key: .hideActiveWindow)
            }
        }
        .formStyle(.grouped)
    }
}

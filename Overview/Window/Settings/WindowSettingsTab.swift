/*
 Window/Settings/WindowSettingsTab.swift
 Overview

 The Previews tab: how previews look and how big they are, where they are
 shown, and when they hide.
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

                SettingsSubsection(title: "Size") {
                    PointsRow(
                        label: "New preview width", value: $defaultWindowWidth, minimum: 100)
                    PointsRow(
                        label: "New preview height", value: $defaultWindowHeight, minimum: 50)
                }

                SettingsSubsection(title: "Aspect Ratio") {
                    Defaults.Toggle("Synchronize aspect ratio", key: .syncAspectRatio)
                    if syncAspectRatio {
                        Defaults.Toggle(
                            "Adjust width instead of height", key: .aspectAdjustsWidth)
                    }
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

/*
 Window/Settings/WindowSettingsTab.swift
 Overview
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

                HStack(spacing: 8) {
                    Text("Opacity")
                    OpacitySlider(value: $windowOpacity)
                    Text("\(Int(windowOpacity * 100))%")
                        .foregroundColor(.secondary)
                        .frame(width: 40)
                }
                Defaults.Toggle("Shadows", key: .windowShadowEnabled)
            }

            Section {
                SettingsSectionHeader(title: "Size", info: .windowSize)

                dimensionField("New preview width", value: $defaultWindowWidth, minimum: 100)
                dimensionField("New preview height", value: $defaultWindowHeight, minimum: 50)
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
        }
        .formStyle(.grouped)
    }

    private func dimensionField(_ label: String, value: Binding<Double>, minimum: Double)
        -> some View
    {
        HStack {
            Text(label)
            Spacer()
            NumberField(value: value, minimum: minimum)
                .frame(width: 80)
                .textFieldStyle(.roundedBorder)
            Text("pt")
                .foregroundColor(.secondary)
        }
    }
}

/*
 Overlay/Settings/OverlaySettingsTab.swift
 Overview
*/

import Defaults
import SwiftUI

struct OverlaySettingsTab: View {
    // Focus Border Settings
    @Default(.focusBorderEnabled) private var focusBorderEnabled
    @Default(.focusBorderWidth) private var focusBorderWidth
    @Default(.focusBorderColor) private var focusBorderColor

    // Source Title Settings
    @Default(.sourceTitleEnabled) private var sourceTitleEnabled
    @Default(.sourceTitleFontSize) private var sourceTitleFontSize
    @Default(.sourceTitleBackgroundOpacity) private var sourceTitleBackgroundOpacity
    @Default(.sourceTitleAtTop) private var sourceTitleAtTop
    @Default(.sourceTitleAlignment) private var sourceTitleAlignment
    @Default(.sourceTitleType) private var sourceTitleType

    // Application Icon Settings
    @Default(.sourceIconEnabled) private var sourceIconEnabled

    var body: some View {
        Form {
            Section {
                SettingsSectionHeader(
                    title: "Focus Border", info: .windowFocus, isOn: $focusBorderEnabled)

                if focusBorderEnabled {
                    PointsRow(label: "Width", value: $focusBorderWidth, minimum: 1)
                    // A plain row: `LabeledContent` sets the label above the swatch.
                    HStack {
                        Text("Color")
                        Spacer()
                        ColorPicker("Color", selection: $focusBorderColor)
                            .labelsHidden()
                    }
                }
            }

            Section {
                SettingsSectionHeader(title: "Title", info: .sourceTitle, isOn: $sourceTitleEnabled)

                if sourceTitleEnabled {
                    Picker("Show", selection: $sourceTitleType) {
                        Text("Window Title").tag(TitleType.windowTitle)
                        Text("Application Name").tag(TitleType.appName)
                        Text("Both").tag(TitleType.fullTitle)
                    }
                    .pickerStyle(.menu)

                    Picker("Position", selection: $sourceTitleAtTop) {
                        Text("Top").tag(true)
                        Text("Bottom").tag(false)
                    }
                    .pickerStyle(.segmented)

                    Picker("Alignment", selection: $sourceTitleAlignment) {
                        Text("Left").tag(TitleAlignment.left)
                        Text("Center").tag(TitleAlignment.center)
                        Text("Right").tag(TitleAlignment.right)
                    }
                    .pickerStyle(.segmented)

                    PointsRow(label: "Font size", value: $sourceTitleFontSize, minimum: 6)
                    OpacityRow(label: "Background", value: $sourceTitleBackgroundOpacity)
                }
            }

            Section {
                SettingsSectionHeader(
                    title: "Application Icon", info: .sourceIcon, isOn: $sourceIconEnabled)
            }
        }
        .formStyle(.grouped)
    }
}

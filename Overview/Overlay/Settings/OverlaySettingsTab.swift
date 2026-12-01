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
                    numberField("Width", value: $focusBorderWidth, minimum: 1)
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

                    numberField("Font size", value: $sourceTitleFontSize, minimum: 6)

                    HStack {
                        Text("Background")
                        OpacitySlider(value: $sourceTitleBackgroundOpacity)
                        Text("\(Int(sourceTitleBackgroundOpacity * 100))%")
                            .foregroundColor(.secondary)
                            .frame(width: 40)
                    }
                }
            }

            Section {
                SettingsSectionHeader(
                    title: "Application Icon", info: .sourceIcon, isOn: $sourceIconEnabled)
            }
        }
        .formStyle(.grouped)
    }

    private func numberField(_ label: String, value: Binding<Double>, minimum: Double)
        -> some View
    {
        HStack {
            Text(label)
            Spacer()
            NumberField(value: value, minimum: minimum)
                .frame(width: 60)
                .textFieldStyle(.roundedBorder)
            Text("pt")
                .foregroundColor(.secondary)
        }
    }
}

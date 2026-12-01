/*
 Preview/Settings/PreviewSettingsTab.swift
 Overview
*/

import Defaults
import SwiftUI

struct PreviewSettingsTab: View {
    // Constants
    private let availableFrameRates = PreviewConstants.availableCaptureFrameRates

    // Preview Settings
    @Default(.captureFrameRate) private var captureFrameRate

    var body: some View {
        Form {
            Section {
                SettingsSectionHeader(
                    title: "Capture", info: .capture, showWarning: captureFrameRate > 10.0)

                Picker("Frame rate", selection: $captureFrameRate) {
                    ForEach(availableFrameRates, id: \.self) { rate in
                        Text("\(Int(rate))").tag(rate)
                    }
                }
                .pickerStyle(.segmented)

                Defaults.Toggle("Update hidden previews at 1 FPS", key: .slowHiddenPreviews)
                Defaults.Toggle("Close a preview when its capture stops", key: .closeOnCaptureStop)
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

/*
 Preview/Settings/PreviewSettingsTab.swift
 Overview

 The Captures tab: how often previews update, and what happens when a capture
 ends. Hiding previews is in the Windows tab, with where they are shown.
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

                // A plain row with the segments at their own width: as a form
                // row, they stretch and drop below the label.
                HStack {
                    Text("Frame rate")
                        .lineLimit(1)
                        .help("Frames per second")
                    Spacer()
                    Picker("Frame rate", selection: $captureFrameRate) {
                        ForEach(availableFrameRates, id: \.self) { rate in
                            Text("\(Int(rate))").tag(rate)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                    .help("Frames per second")
                }

                Defaults.Toggle("Update hidden previews at 1 FPS", key: .slowHiddenPreviews)
                Defaults.Toggle("Close a preview when its capture stops", key: .closeOnCaptureStop)
            }
        }
        .formStyle(.grouped)
    }
}

/*
 Preview/Settings/CaptureSettingsSection.swift
 Overview

 How often previews update, and what happens when a capture ends. Shown first
 in the Capture tab.
*/

import Defaults
import SwiftUI

struct CaptureSettingsSection: View {
    // Constants
    private let availableFrameRates = PreviewConstants.availableCaptureFrameRates

    // Preview Settings
    @Default(.captureFrameRate) private var captureFrameRate

    var body: some View {
        Section {
            SettingsSectionHeader(
                title: "Capture", info: .capture, showWarning: captureFrameRate > 10.0)

            // A plain row with the segments at their own width: as a form row,
            // they stretch and drop below the label.
            HStack {
                Text("FPS")
                    .lineLimit(1)
                    .help("Frames per second")
                Spacer()
                Picker("FPS", selection: $captureFrameRate) {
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
            Defaults.Toggle(
                "Update the focused window's preview at 1 FPS", key: .slowFocusedPreviews)
            Defaults.Toggle("Close a preview when its capture stops", key: .closeOnCaptureStop)
        }
    }
}

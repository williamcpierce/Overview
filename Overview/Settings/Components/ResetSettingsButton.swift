/*
 Settings/Components/ResetSettingsButton.swift
 Overview
*/

import SwiftUI

struct ResetSettingsButton: View {
    // Dependencies
    @ObservedObject var settingsManager: SettingsManager

    // Private State
    @State private var showingResetAlert: Bool = false

    var body: some View {
        Button("Reset All Settings") {
            showingResetAlert = true
        }
        .alert("Reset All Settings?", isPresented: $showingResetAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) {
                settingsManager.resetAllSettings()
            }
        } message: {
            Text(
                "Every setting returns to its default, and all layouts and keyboard shortcuts are deleted. This cannot be undone."
            )
        }
    }
}

/*
 Source/Settings/SwitchingSettingsSection.swift
 Overview

 How Overview switches to a source window, and whether it has the Accessibility
 permission that needs.
*/

import Combine
import Defaults
import SwiftUI

struct SwitchingSettingsSection: View {
    // Private State
    @State private var isAccessibilityGranted: Bool = AccessibilityPermission.isGranted

    /// Permission can change in System Settings while this is open.
    private let permissionChecks = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        Section {
            SettingsSectionHeader(title: "Switching to Windows", info: .switching)

            Defaults.Toggle(
                "Switch to the previewed window, not only its application",
                key: .switchesToExactWindow)
            Defaults.Toggle(
                "Move the pointer slightly after a shortcut switches windows",
                key: .nudgesPointerAfterSwitching)
            Defaults.Toggle(
                "Minimize the application's other previewed windows when switching",
                key: .minimizesOtherSourcesOnSwitch)

            LabeledContent("Accessibility permission") {
                HStack {
                    Text(isAccessibilityGranted ? "Allowed" : "Not allowed")
                        .foregroundColor(isAccessibilityGranted ? .secondary : .red)
                    if !isAccessibilityGranted {
                        Button("Open System Settings…") {
                            AccessibilityPermission.openSystemSettings()
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
        .onReceive(permissionChecks) { _ in
            let granted = AccessibilityPermission.isGranted
            if granted != isAccessibilityGranted {
                isAccessibilityGranted = granted
            }
        }
    }
}

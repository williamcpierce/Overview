/*
 Update/Settings/UpdateSettingsTab.swift
 Overview

 Created by William Pierce on 2/4/25.
*/

import Defaults
import Sparkle
import SwiftUI

struct UpdateSettingsTab: View {
    // Dependencies
    @ObservedObject private var updateManager: UpdateManager

    // Private State
    @State private var automaticallyChecksForUpdates: Bool
    @State private var automaticallyDownloadsUpdates: Bool
    @State private var showingUpdateInfo: Bool = false

    init(updateManager: UpdateManager) {
        self.updateManager = updateManager
        self.automaticallyChecksForUpdates = updateManager.updater.automaticallyChecksForUpdates
        self.automaticallyDownloadsUpdates = updateManager.updater.automaticallyDownloadsUpdates
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Software Updates")
                        .font(.headline)
                    Spacer()
                    InfoPopover(
                        content: .updates,
                        isPresented: $showingUpdateInfo
                    )
                }
                .padding(.bottom, 4)

                VStack {
                    Toggle("Automatically check for updates", isOn: $automaticallyChecksForUpdates)
                        .onChange(of: automaticallyChecksForUpdates) { newValue in
                            updateManager.updater.automaticallyChecksForUpdates = newValue
                        }

                    Toggle("Automatically download updates", isOn: downloadToggleState)
                        .disabled(!automaticallyChecksForUpdates)
                        .onChange(of: automaticallyDownloadsUpdates) { newValue in
                            updateManager.updater.automaticallyDownloadsUpdates = newValue
                        }

                    Defaults.Toggle("Include beta updates", key: .enableBetaUpdates)
                        .help("Also offer test releases, which may be less reliable.")
                }

                HStack {
                    Spacer()
                    Button("Check Now") {
                        updateManager.checkForUpdates()
                    }
                    .disabled(!updateManager.canCheckForUpdates)
                }
            }
        }
        .formStyle(.grouped)
    }

    // Shows off while checking is disabled, without discarding the saved choice.
    private var downloadToggleState: Binding<Bool> {
        Binding(
            get: { automaticallyChecksForUpdates && automaticallyDownloadsUpdates },
            set: { automaticallyDownloadsUpdates = $0 }
        )
    }
}

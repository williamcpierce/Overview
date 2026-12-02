/*
 Window/Settings/LaunchAtLoginToggle.swift
 Overview

 Registers Overview as a login item. macOS holds the setting, so it is read
 from the system and not stored by Overview.
*/

import ServiceManagement
import SwiftUI

/// The parts of `SMAppService` that Overview uses, so that tests can stand in for
/// the login item service.
protocol LoginItem {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItem {}

@MainActor
final class LaunchAtLogin: ObservableObject {
    @Published private(set) var status: SMAppService.Status

    private let item: LoginItem
    private let logger = AppLogger.settings

    init(item: LoginItem = SMAppService.mainApp) {
        self.item = item
        status = item.status
    }

    /// Registered, whether or not the user still has to approve it.
    var isOn: Bool { status == .enabled || status == .requiresApproval }

    var needsApproval: Bool { status == .requiresApproval }

    func set(_ enabled: Bool) {
        do {
            if enabled {
                try item.register()
            } else {
                try item.unregister()
            }
        } catch {
            logger.logError(error, context: "Failed to change the login item")
        }
        refresh()
    }

    func refresh() {
        status = item.status
    }
}

struct LaunchAtLoginToggle: View {
    @StateObject private var login = LaunchAtLogin()

    var body: some View {
        VStack(alignment: .leading) {
            Toggle(
                "Launch Overview at login",
                isOn: Binding(get: { login.isOn }, set: { login.set($0) })
            )

            if login.needsApproval {
                Button("Allow in System Settings") {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        }
        .onAppear { login.refresh() }
    }
}

/*
 Settings/SettingsManager.swift
 Overview

 Created by William Pierce on 1/12/25.

 Manages centralized settings operations and reset functionality across the application.
*/

import Defaults
import Sparkle
import SwiftUI

@MainActor
final class SettingsManager: ObservableObject {
    // Dependencies
    private let updateManager: UpdateManager
    private let layoutManager: LayoutManager
    private let shortcutManager: ShortcutManager
    private let logger = AppLogger.settings

    // Services
    let diagnosticService: DiagnosticService

    init(
        updateManager: UpdateManager, layoutManager: LayoutManager, shortcutManager: ShortcutManager
    ) {
        self.updateManager = updateManager
        self.layoutManager = layoutManager
        self.shortcutManager = shortcutManager
        self.diagnosticService = DiagnosticService(
            shortcutManager: shortcutManager, layoutManager: layoutManager)

        logger.debug("Settings manager initialized with diagnostic service")
    }

    // MARK: - Settings Reset

    func resetAllSettings() {
        logger.info("Initiating settings reset")
        shortcutManager.resetShortcuts()
        layoutManager.resetToDefaults()
        Defaults.reset(Defaults.Keys.preferenceNames)
        logger.info("Settings reset completed successfully")
    }

    // MARK: - Diagnostic Functions

    func generateDiagnosticReport() async throws -> String {
        return try await diagnosticService.generateDiagnosticReport()
    }

    func saveDiagnosticReport(_ report: String) async throws -> URL {
        return try await diagnosticService.saveDiagnosticReport(report)
    }
}

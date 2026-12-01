/*
 Update/UpdateManager.swift
 Overview

 Created by William Pierce on 2/10/25.

 Coordinates update checking and status tracking through the Sparkle
 framework integration.
*/

import Defaults
import Sparkle
import SwiftUI

@MainActor
final class UpdateManager: ObservableObject {
    // Dependencies
    private let logger = AppLogger.settings
    private let updaterController: SPUStandardUpdaterController
    /// Sparkle holds its delegate weakly.
    private let channels = UpdateChannels()

    // Published State
    @Published private(set) var updater: SPUUpdater
    @Published private(set) var canCheckForUpdates: Bool = false

    /// - Parameter startingUpdater: Tests pass false, so nothing checks for updates.
    init(startingUpdater: Bool = true) {
        logger.debug("Initializing update manager")

        updaterController = SPUStandardUpdaterController(
            startingUpdater: startingUpdater,
            updaterDelegate: channels,
            userDriverDelegate: nil
        )
        updater = updaterController.updater

        updater.publisher(for: \.canCheckForUpdates)
            .assign(to: &$canCheckForUpdates)

        logger.debug("Update manager initialization complete")
    }

    // MARK: - Public Methods

    func checkForUpdates() {
        logger.info("Initiating update check")
        updater.checkForUpdates()
    }
}

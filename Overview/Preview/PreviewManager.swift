/*
 Preview/PreviewManager.swift
 Overview

 Manages the initialization and coordination of preview windows,
 handling capture system setup and source window list management.
*/

import Combine
import ScreenCaptureKit
import SwiftUI

@MainActor
final class PreviewManager: ObservableObject {
    // Published State
    @Published private(set) var availableSources: [SCWindow] = []
    @Published private(set) var sourceListVersion: UUID = UUID()
    @Published var editModeEnabled: Bool = false
    @Published var hideAllPreviews: Bool = false

    // Dependencies
    private let sourceManager: SourceManager
    private let permissionManager: PermissionManager
    private let logger = AppLogger.interface

    // Private State
    private var windowListSubscription: AnyCancellable?

    init(sourceManager: SourceManager, permissionManager: PermissionManager) {
        self.sourceManager = sourceManager
        self.permissionManager = permissionManager
        logger.debug("Initializing preview manager")

        windowListSubscription = sourceManager.$sourceTitles
            .map { Set($0.keys) }
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                Task { await self?.updateAvailableSources(onlyIfChanged: true) }
            }
    }

    /// The menu bar icon for the previews' state: outlined while all are hidden,
    /// with a third layer in edit mode.
    nonisolated static func menuBarSymbol(hidingAll: Bool, editing: Bool) -> String {
        switch (hidingAll, editing) {
        case (false, false): return "square.2.layers.3d.top.filled"
        case (true, false): return "square.2.layers.3d"
        case (false, true): return "square.3.layers.3d.middle.filled"
        case (true, true): return "square.3.layers.3d"
        }
    }

    var menuBarSymbol: String {
        Self.menuBarSymbol(hidingAll: hideAllPreviews, editing: editModeEnabled)
    }

    /// Asks for permission if needed, then lists the available sources.
    func prepareSources() async {
        do {
            try await permissionManager.ensurePermission()
            await updateAvailableSources()
        } catch {
            logger.logError(error, context: "Could not prepare the source list")
        }
    }

    func startSourcePreview(captureCoordinator: CaptureCoordinator, source: SCWindow?) {
        guard let selectedSource: SCWindow = source else {
            logger.warning("Cannot start preview: no source window selected")
            return
        }

        logger.debug("Starting preview for source window: '\(selectedSource.title ?? "Untitled")'")
        captureCoordinator.selectedSource = selectedSource

        Task {
            do {
                try await captureCoordinator.startCapture()
                logger.info("Preview started successfully")
            } catch {
                logger.logError(error, context: "Preview initialization failed")
            }
        }
    }

    /// - Parameter onlyIfChanged: Leaves the list alone when it offers the same
    ///   windows, so that an automatic refresh does not rebuild an open picker.
    func updateAvailableSources(onlyIfChanged: Bool = false) async {
        if permissionManager.permissionStatus != .granted {
            logger.debug("Skipping source update: permission not granted")
            return
        }

        do {
            let sources = try await sourceManager.filteredSources()
            if onlyIfChanged && Self.listing(sources) == Self.listing(availableSources) {
                return
            }
            availableSources = sources
            sourceListVersion = UUID()
            logger.debug("Source window list updated: \(sources.count) available sources")
        } catch {
            logger.logError(error, context: "Failed to retrieve available source windows")
        }
    }

    private static func listing(_ sources: [SCWindow]) -> [CGWindowID: String] {
        Dictionary(
            sources.map { ($0.windowID, $0.title ?? "") }, uniquingKeysWith: { first, _ in first })
    }
}

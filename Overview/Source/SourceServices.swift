/*
 Source/SourceServices.swift
 Overview

 The shared filter, focus, window and observer services for sources.
*/

import ScreenCaptureKit

@MainActor
final class SourceServices {
    // Dependencies
    let sourceFilter: SourceFilterService
    let sourceFocus: SourceFocusService
    let sourceObserver: SourceObserverService
    let sourceWindows: SourceWindowService
    private let logger = AppLogger.sources

    // Singleton
    static let shared = SourceServices()

    private init() {
        self.sourceFilter = SourceFilterService()
        self.sourceWindows = SourceWindowService()
        self.sourceFocus = SourceFocusService(sourceWindows: sourceWindows)
        self.sourceObserver = SourceObserverService()
        logger.debug("Initializing source services")
    }

    // MARK: - Focus Management

    func focusSource(_ source: SCWindow) {
        sourceFocus.focusSource(source: source)
    }

    func focusSource(withTitle title: String) -> Bool {
        sourceFocus.focusSource(withTitle: title)
    }

    // MARK: - State Observation

    func addObserver(
        id: UUID,
        onFocusChanged: @escaping () async -> Void,
        onTitleChanged: @escaping () async -> Void
    ) {
        sourceObserver.addObserver(
            id: id,
            onFocusChanged: onFocusChanged,
            onTitleChanged: onTitleChanged
        )
    }

    func removeObserver(id: UUID) {
        sourceObserver.removeObserver(id: id)
    }
}

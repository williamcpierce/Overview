/*
 Source/Services/SourceObserverService.swift
 Overview

 Tells observers when focus may have changed (another application, or one of
 Overview's windows, became active), and as often as the title polling rate
 says (twice a second unless changed), to check window titles and sizes.
*/

import Combine
import Defaults
import ScreenCaptureKit

final class SourceObserverService {
    // Dependencies
    private let logger = AppLogger.sources

    /// Every check asks the window server, whose connection is shared with drawing,
    /// so under many busy previews each one risks a stall of the main thread: ten
    /// checks a second stalled it for up to half a second at a time. A preview
    /// follows its window being renamed or closed within one interval.
    static var titleCheckInterval: TimeInterval {
        TitlePolling.interval(forRate: Defaults[.titlePollingRate])
    }

    // Private State
    private var focusObservers: [UUID: () async -> Void] = [:]
    private var titleCheckTimer: Timer?
    private var rateObserver: AnyCancellable?
    private var titleObservers: [UUID: () async -> Void] = [:]
    /// Listing windows can take longer than the interval, so a check is skipped
    /// while the last one is still running rather than piling up behind it.
    private var isCheckingTitles: Bool = false
    private var sourceObserver: NSObjectProtocol?
    private var workspaceObserver: NSObjectProtocol?

    deinit {
        stopObserving()
    }

    // MARK: - Public Methods

    func addObserver(
        id: UUID,
        onFocusChanged: @escaping () async -> Void,
        onTitleChanged: @escaping () async -> Void
    ) {
        logger.debug("Adding state observer: \(id)")

        focusObservers[id] = onFocusChanged
        titleObservers[id] = onTitleChanged

        if focusObservers.count == 1 {
            startObserving()
        }
    }

    func removeObserver(id: UUID) {
        logger.debug("Removing state observer: \(id)")
        focusObservers.removeValue(forKey: id)
        titleObservers.removeValue(forKey: id)

        if focusObservers.isEmpty {
            stopObserving()
        }
    }

    // MARK: - Private Methods

    private func startObserving() {
        logger.info("Starting source window state observation")
        setupWorkspaceObserver()
        setupSourceObserver()
        startTitleChecks()

        // A new rate applies at once, not at the next launch.
        rateObserver = Defaults.publisher(.titlePollingRate, options: [])
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.rateObserver != nil else { return }
                    self.startTitleChecks()
                }
            }
    }

    private func stopObserving() {
        logger.info("Stopping source window state observation")

        if let observer = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        if let observer = sourceObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        titleCheckTimer?.invalidate()
        rateObserver = nil
        workspaceObserver = nil
        sourceObserver = nil
        titleCheckTimer = nil
    }

    private func setupWorkspaceObserver() {
        logger.debug("Configuring workspace observer")

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { [weak self] in
                guard let observers = self?.focusObservers else { return }
                for callback in observers.values {
                    await callback()
                }
            }
        }
    }

    private func setupSourceObserver() {
        logger.debug("Configuring source window observer")

        sourceObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { [weak self] in
                guard let observers = self?.focusObservers else { return }
                for callback in observers.values {
                    await callback()
                }
            }
        }
    }

    private func startTitleChecks() {
        titleCheckTimer?.invalidate()
        logger.debug("Starting title check timer")

        titleCheckTimer = Timer.scheduledTimer(
            withTimeInterval: Self.titleCheckInterval, repeats: true
        ) {
            [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.checkTitles()
            }
        }
    }

    @MainActor
    private func checkTitles() async {
        guard !isCheckingTitles else { return }
        isCheckingTitles = true
        defer { isCheckingTitles = false }

        for callback in titleObservers.values {
            await callback()
        }
    }
}

/*
 Source/SourceManager.swift
 Overview

 The windows that can be previewed, their titles and sizes, which application
 is in use, and switching to a source.
*/

import Defaults
import ScreenCaptureKit
import SwiftUI

@MainActor
final class SourceManager: ObservableObject {
    // Dependencies
    private let permissionManager: PermissionManager
    private let sourceServices: SourceServices = SourceServices.shared
    private let captureServices: CaptureServices = CaptureServices.shared
    private let logger = AppLogger.sources

    // Published State
    @Published private(set) var focusedBundleId: String?
    @Published private(set) var focusedProcessId: pid_t?
    @Published private(set) var isOverviewActive: Bool = true
    @Published private(set) var sourceTitles: [SourceID: String] = [:]
    @Published private(set) var sourceSizes: [SourceID: CGSize] = [:]

    // Private State
    private let observerId = UUID()
    private let listWindows: (() async throws -> [SCWindow])?
    private let readCensus: CensusReader
    /// ScreenCaptureKit's list of windows, with the census it was read under. Listing
    /// is slow and its cost grows with every window on the system, so the same list
    /// answers every request until a window changes.
    private var snapshot: Snapshot?
    private var listing: (census: WindowCensus, task: Task<[SCWindow], Error>)?
    private let sourceFilter: SourceFilterService?
    private let focusOverride: ((SCWindow) -> Void)?

    // Type Definitions
    typealias SourceID = WindowCensus.WindowID
    typealias CensusReader = @MainActor () async -> WindowCensus

    private struct Snapshot {
        let census: WindowCensus
        let windows: [SCWindow]
        let readAt: Date
    }

    /// How long a list of windows is trusted while the census shows no change, in case
    /// ScreenCaptureKit was behind the window server when it was read.
    static let snapshotLifetime: TimeInterval = 2

    /// The optional parameters let tests work with their own windows.
    init(
        permissionManager: PermissionManager,
        listWindows: (() async throws -> [SCWindow])? = nil,
        sourceFilter: SourceFilterService? = nil,
        focus: ((SCWindow) -> Void)? = nil,
        census: @escaping CensusReader = SourceManager.readCensusInBackground
    ) {
        self.permissionManager = permissionManager
        self.listWindows = listWindows
        self.readCensus = census
        self.sourceFilter = sourceFilter
        self.focusOverride = focus
        setupObservers()
        logger.debug("Source window manager initialization complete")
    }

    deinit {
        // The observer service is shared and would otherwise keep the registration.
        let id = observerId
        let services = sourceServices
        Task { @MainActor in
            services.removeObserver(id: id)
        }
    }

    /// Asking the window server for every window takes a round trip, which is slow
    /// while it is busy drawing previews, so it is not made on the main thread.
    nonisolated static func readCensusInBackground() async -> WindowCensus {
        await Task.detached(priority: .utility) { WindowCensus.current() }.value
    }

    // MARK: - Public Methods

    func focusSource(_ source: SCWindow) {
        logger.debug("Processing source window focus request: '\(source.title ?? "untitled")'")
        if let focusOverride {
            focusOverride(source)
            return
        }
        sourceServices.focusSource(source)
    }

    func focusSource(withTitle title: String) -> Bool {
        logger.debug("Processing title-based focus request: '\(title)'")
        let success = sourceServices.focusSource(withTitle: title)

        if !success {
            logger.error("Failed to focus source window: '\(title)'")
        }

        return success
    }

    /// The windows a preview may show, after the source filter.
    func filteredSources() async throws -> [SCWindow] {
        if permissionManager.permissionStatus != .granted {
            logger.debug("Skipping source retrieval: permission not granted")
            return []
        }

        logger.debug("Retrieving filtered window list")
        let availableSources = try await allWindows()

        let filteredSources = (sourceFilter ?? sourceServices.sourceFilter).filterSources(
            availableSources,
            appFilterNames: Defaults[.appFilterNames],
            isFilterBlocklist: Defaults[.filterMode] == FilterMode.blocklist,
            titleTerms: Defaults[.titleFilterTerms]
        )

        logger.info("Retrieved \(filteredSources.count) filtered source windows")
        return filteredSources
    }

    // MARK: - Private Methods

    /// The windows ScreenCaptureKit offers. It is asked again only when the census has
    /// changed or the last answer is old, and requests made meanwhile share one
    /// answer: a window opening or closing prompts several parts of the app at once.
    private func allWindows() async throws -> [SCWindow] {
        let census = await readCensus()
        if let snapshot, snapshot.census == census,
            Date().timeIntervalSince(snapshot.readAt) < Self.snapshotLifetime
        {
            return snapshot.windows
        }

        if let listing, listing.census == census {
            return try await listing.task.value
        }

        let task = Task { [listWindows, captureServices] in
            if let listWindows {
                return try await listWindows()
            }
            return try await captureServices.availableSources()
        }
        listing = (census, task)
        defer {
            if listing?.task == task { listing = nil }
        }

        let windows = try await task.value
        snapshot = Snapshot(census: census, windows: windows, readAt: Date())
        return windows
    }

    private func setupObservers() {
        sourceServices.addObserver(
            id: observerId,
            onFocusChanged: { [weak self] in await self?.updateFocusedSource() },
            onTitleChanged: { [weak self] in await self?.updateSourceTitles() }
        )

        logger.info("Window observers configured successfully")
    }

    private func updateFocusedSource() async {
        guard let activeApp: NSRunningApplication = NSWorkspace.shared.frontmostApplication else {
            logger.debug("No active application found")
            return
        }

        focusedProcessId = resolveFocusedProcessId(for: activeApp)
        focusedBundleId = activeApp.bundleIdentifier
        isOverviewActive = activeApp.bundleIdentifier == Bundle.main.bundleIdentifier

        logger.debug("Focus state updated: bundleId=\(activeApp.bundleIdentifier ?? "unknown")")
    }

    /// Resolves the process identifier of the frontmost application.
    ///
    /// `NSWorkspace` reports a process identifier of -1 for some applications on
    /// macOS 27, while still reporting their bundle identifier. Applications
    /// launched from outside the standard locations, such as the EVE clients in
    /// Application Support, are affected. For those, fall back to asking each
    /// known source process whether it is active, which is still reported
    /// correctly, and which distinguishes between multiple processes of the same
    /// application where the bundle identifier cannot.
    private func resolveFocusedProcessId(for activeApp: NSRunningApplication) -> pid_t? {
        let reportedProcessId = activeApp.processIdentifier

        guard reportedProcessId == -1 else { return reportedProcessId }

        let candidates = Set(sourceTitles.keys.map(\.processID))
        let activeProcessId = candidates.first { candidate in
            NSRunningApplication(processIdentifier: candidate)?.isActive == true
        }

        if let activeProcessId {
            logger.debug("Recovered focused process ID by activity: \(activeProcessId)")
        } else {
            logger.debug(
                "No active source process found for \(activeApp.bundleIdentifier ?? "unknown")")
        }

        return activeProcessId
    }

    /// Follows the window server's titles and sizes, which is cheap, and leaves
    /// ScreenCaptureKit's list of windows until someone needs it.
    func updateSourceTitles() async {
        if permissionManager.permissionStatus != .granted {
            logger.debug("Skipping title update: permission not granted")
            return
        }

        let census = await readCensus()
        let titles = census.titles
        let sizes = census.sizes

        // Publishing unchanged values would redraw every preview ten times a second.
        if titles != sourceTitles {
            sourceTitles = titles
        }
        if sizes != sourceSizes {
            sourceSizes = sizes
        }
    }
}

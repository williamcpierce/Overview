/*
 Source/SourceManager.swift
 Overview

 The windows that can be previewed, their titles and sizes, which application
 and which window is in use, which previewed windows are minimized, and
 switching to and acting on a source.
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
    /// The window in use in the focused application, where Accessibility
    /// permission tells it. Nil means only the application is known.
    @Published private(set) var focusedWindowId: CGWindowID?
    /// Previewed windows that are minimized, where Accessibility permission tells.
    @Published private(set) var minimizedSources: Set<SourceID> = []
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
    private let readMainWindow: MainWindowReader
    private let accessibilityObserver = SourceAccessibilityObserver()
    /// Focus updates wait for another application, so a slow one must not
    /// overwrite a newer one.
    private var focusUpdateCount = 0
    private var pendingWindowCheck: Task<Void, Never>?
    /// The previewed windows as last followed, so that nothing is redone while
    /// they stay the same.
    private var followedSources: Set<SourceID> = []

    /// Installed by the app: the windows open previews show, whose applications
    /// are observed and whose minimized state is followed.
    var previewedSources: () -> [SourceID] = { [] }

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

    typealias MainWindowReader = (pid_t) async -> CGWindowID?

    /// The optional parameters let tests work with their own windows, and say
    /// which window of an application is in use.
    init(
        permissionManager: PermissionManager,
        listWindows: (() async throws -> [SCWindow])? = nil,
        sourceFilter: SourceFilterService? = nil,
        focus: ((SCWindow) -> Void)? = nil,
        census: @escaping CensusReader = SourceManager.readCensusInBackground,
        mainWindow: @escaping MainWindowReader = SourceManager.readMainWindowInBackground
    ) {
        self.permissionManager = permissionManager
        self.listWindows = listWindows
        self.readCensus = census
        self.sourceFilter = sourceFilter
        self.focusOverride = focus
        self.readMainWindow = mainWindow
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

    /// Asking another application waits for it, so it is not done on the main
    /// thread, where a hung game client would stall every preview.
    nonisolated static func readMainWindowInBackground(of processID: pid_t) async -> CGWindowID? {
        await Task.detached(priority: .userInitiated) {
            SourceWindowService.mainWindowID(of: processID)
        }.value
    }

    // MARK: - Public Methods

    /// Acts on the window wherever it is, a full screen window included, without
    /// switching to its desktop.
    @discardableResult
    func perform(_ action: SourceWindowAction, on source: SCWindow) -> Bool {
        guard let window = SourceWindow(source) else { return false }
        let succeeded = sourceServices.sourceWindows.perform(action, on: window)
        scheduleWindowCheck()
        return succeeded
    }

    /// What the window is doing and allows, asked off the main thread, since a
    /// hung application would keep the caller waiting.
    func state(of source: SCWindow) async -> SourceWindowState? {
        guard let window = SourceWindow(source) else { return nil }
        let windows = sourceServices.sourceWindows
        return await Task.detached(priority: .userInitiated) { windows.state(of: window) }.value
    }

    func focusSource(_ source: SCWindow) {
        logger.debug("Processing source window focus request: '\(source.title ?? "untitled")'")
        if let focusOverride {
            focusOverride(source)
            return
        }
        sourceServices.focusSource(source)
        if let processID = source.owningApplication?.processID {
            minimizeOtherSources(
                switchedTo: SwitchTarget(processID: processID, windowID: source.windowID))
        }
    }

    func focusSource(withTitle title: String) -> Bool {
        logger.debug("Processing title-based focus request: '\(title)'")
        // Found before switching, while the window list is as the switch finds it.
        let target = Defaults[.minimizesOtherSourcesOnSwitch] ? Self.switchTarget(for: title) : nil
        let success = sourceServices.focusSource(withTitle: title)

        if !success {
            logger.error("Failed to focus source window: '\(title)'")
        } else if let target {
            minimizeOtherSources(switchedTo: target)
        }

        return success
    }

    /// The window a switch went to, or only its process when the application
    /// chooses the window.
    struct SwitchTarget: Equatable {
        let processID: pid_t
        let windowID: CGWindowID?
    }

    /// The other previewed windows of the application switched to, which are not
    /// minimized already (issue #60). When the application chooses its own
    /// window, none of its process's windows is minimized, since that may be the
    /// one it brings forward.
    nonisolated static func sourcesToMinimize(
        switchedTo target: SwitchTarget, switchesToExactWindow: Bool, previewed: [SourceID],
        minimized: Set<SourceID>, bundleIdentifier: (pid_t) -> String?
    ) -> [SourceID] {
        let targetWindow = switchesToExactWindow ? target.windowID : nil
        let targetBundle = bundleIdentifier(target.processID)
        var seen = Set<SourceID>()
        return previewed.filter { source in
            guard seen.insert(source).inserted, !minimized.contains(source) else { return false }
            if source.processID == target.processID {
                guard let targetWindow else { return false }
                return source.windowID != targetWindow
            }
            guard let targetBundle else { return false }
            return bundleIdentifier(source.processID) == targetBundle
        }
    }

    /// The window a title switch goes to, found as the switch finds it.
    private static func switchTarget(for title: String) -> SwitchTarget? {
        let windows =
            CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[CFString: Any]] ?? []
        return SourceFocusService.target(matching: title, in: windows).map {
            SwitchTarget(processID: $0.processID, windowID: $0.window?.windowID)
        }
    }

    /// When the setting is on, minimizes the other previewed windows of the
    /// application just switched to, so that clients not in use stop drawing.
    /// Each asks its application, so it is done off the main thread.
    private func minimizeOtherSources(switchedTo target: SwitchTarget) {
        guard Defaults[.minimizesOtherSourcesOnSwitch] else { return }
        let others = Self.sourcesToMinimize(
            switchedTo: target, switchesToExactWindow: Defaults[.switchesToExactWindow],
            previewed: previewedSources(), minimized: minimizedSources,
            bundleIdentifier: { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier })
        guard !others.isEmpty else { return }

        logger.info("Minimizing \(others.count) other previewed windows")
        let windows = sourceServices.sourceWindows
        Task { [weak self] in
            await Task.detached(priority: .userInitiated) {
                guard AccessibilityPermission.isGranted else { return }
                for source in others {
                    windows.perform(
                        .minimize,
                        on: SourceWindow(processID: source.processID, windowID: source.windowID))
                }
            }.value
            self?.scheduleWindowCheck()
        }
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

        accessibilityObserver.onChange = { [weak self] change in
            Task { @MainActor [weak self] in
                switch change {
                case .focus: await self?.updateFocusedSource()
                case .windows: self?.scheduleWindowCheck()
                }
            }
        }

        logger.info("Window observers configured successfully")
    }

    private func updateFocusedSource() async {
        guard let activeApp: NSRunningApplication = NSWorkspace.shared.frontmostApplication else {
            logger.debug("No active application found")
            return
        }

        focusUpdateCount += 1
        let update = focusUpdateCount
        let processId = resolveFocusedProcessId(for: activeApp)
        let windowId: CGWindowID? =
            if let processId { await readMainWindow(processId) } else { nil }
        guard update == focusUpdateCount else { return }

        // Assigned together, after the wait, so that no preview sees the new
        // application with the old window. Only changes are published.
        if focusedProcessId != processId {
            focusedProcessId = processId
        }
        if focusedWindowId != windowId {
            focusedWindowId = windowId
        }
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

    /// An observed window changes many times a second while it is dragged, so
    /// the checks it prompts are run one at a time, a moment apart.
    private func scheduleWindowCheck() {
        guard pendingWindowCheck == nil else { return }
        pendingWindowCheck = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 50_000_000)
            guard let self else { return }
            self.pendingWindowCheck = nil
            await self.updateSourceTitles()
            await self.updateMinimizedSources()
        }
    }

    /// Observes the applications that have a preview, and no others. Run with
    /// every title check, so that it follows previews opening and closing.
    private func followPreviewedApplications() {
        let previewed = Set(previewedSources())
        guard previewed != followedSources else { return }
        followedSources = previewed

        accessibilityObserver.observe(processIDs: Set(previewed.map(\.processID)))
        Task { await updateMinimizedSources() }
    }

    private func updateMinimizedSources() async {
        let previewed = previewedSources()
        let windows = sourceServices.sourceWindows
        let minimized: Set<SourceID> = await Task.detached(priority: .utility) {
            guard AccessibilityPermission.isGranted else { return [] }
            return Set(
                previewed.filter {
                    windows.isMinimized(
                        SourceWindow(processID: $0.processID, windowID: $0.windowID)) == true
                })
        }.value

        if minimized != minimizedSources {
            minimizedSources = minimized
        }
    }

    /// Follows the window server's titles and sizes, which is cheap, and leaves
    /// ScreenCaptureKit's list of windows until someone needs it.
    func updateSourceTitles() async {
        if permissionManager.permissionStatus != .granted {
            logger.debug("Skipping title update: permission not granted")
            return
        }

        followPreviewedApplications()

        let census = await readCensus()
        let titles = census.titles
        let sizes = census.sizes

        // Publishing unchanged values would redraw every preview on every check.
        if titles != sourceTitles {
            sourceTitles = titles
        }
        if sizes != sourceSizes {
            sourceSizes = sizes
        }
    }
}

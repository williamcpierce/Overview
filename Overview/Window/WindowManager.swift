/*
 Window/WindowManager.swift
 Overview

 The open preview windows: creating, closing and duplicating them, applying
 layouts, opening the previews of layouts that open with their windows, and
 restoring them on launch.
*/

import Combine
import Defaults
import ScreenCaptureKit
import SwiftUI

@MainActor
final class WindowManager: ObservableObject {
    // Dependencies
    private let previewManager: PreviewManager
    private let sourceManager: SourceManager
    private let layoutManager: LayoutManager
    private let permissionManager: PermissionManager
    private let windowServices: WindowServices = WindowServices.shared
    private let logger = AppLogger.interface

    // Private State
    private var activeWindows: Set<NSWindow> = []
    private var windowDelegates: [NSWindow: WindowDelegate] = [:]
    private var windowCoordinators: [NSWindow: CaptureCoordinator] = [:]
    private var sessionWindowCounter: Int
    private var screenObserver: NSObjectProtocol?
    /// Whether this session has opened its saved previews. Until it has, the saved
    /// ones are still the only copy, so quitting must not replace them.
    private var hasHandledLaunch: Bool = false
    private var permissionSubscription: AnyCancellable?
    private var followSubscriptions = Set<AnyCancellable>()
    /// A capture that stops may leave a layout's preview waiting for its window.
    private var captureSubscriptions: [NSWindow: AnyCancellable] = [:]
    /// The previews opened for layouts that open with their windows.
    private var followedPreviews: [LayoutFollowing.Entry: NSWindow] = [:]
    /// The window each of those last opened a preview for.
    private var followedWindowIDs: [LayoutFollowing.Entry: CGWindowID] = [:]
    private var isFollowing: Bool = false
    private var needsFollowing: Bool = false
    /// Saved previews still looking for their window. Layouts are not followed
    /// meanwhile, or a window could get a second preview.
    private var reattachesInProgress: Int = 0
    private let sourceSearchAttempts: Int = 5
    private let sourceSearchInterval: UInt64 = 600_000_000

    init(
        previewManager: PreviewManager,
        sourceManager: SourceManager,
        permissionManager: PermissionManager,
        layoutManager: LayoutManager
    ) {
        self.previewManager = previewManager
        self.sourceManager = sourceManager
        self.permissionManager = permissionManager
        self.layoutManager = layoutManager
        self.sessionWindowCounter = 0
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.rescueUnreachableWindows()
            }
        }
        windowServices.windowStorage.sourceOfWindow = { [weak self] window in
            guard Defaults[.rememberPreviewSources],
                let source = self?.windowCoordinators[window]?.selectedSource
            else { return nil }
            return SavedSource(source)
        }
        windowServices.windowStorage.previewWindows = { [weak self] in
            guard let self else { return WindowStorageService.windowsShowingPreviews() }
            // In the application's order, which is stable, rather than the set's.
            return NSApp.windows.filter { self.activeWindows.contains($0) }
        }
        setupFollowing()
        logger.debug("Window manager initialized")
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    var captureCoordinators: [CaptureCoordinator] {
        Array(windowCoordinators.values)
    }

    /// The applications shown by open previews, from top to bottom and then left to right.
    func cycleTargets() -> [CycleTarget] {
        activeWindows
            .sorted { first, second in
                (-first.frame.maxY, first.frame.minX) < (-second.frame.maxY, second.frame.minX)
            }
            .compactMap { window in
                guard let source = windowCoordinators[window]?.selectedSource,
                    let processID = source.owningApplication?.processID
                else { return nil }

                return CycleTarget(processID: processID, windowID: source.windowID) {
                    [weak self] in
                    self?.sourceManager.focusSource(source)
                }
            }
    }

    /// The windows open previews show.
    func previewedSources() -> [SourceManager.SourceID] {
        windowCoordinators.values.compactMap { coordinator in
            guard let source = coordinator.selectedSource,
                let processID = source.owningApplication?.processID
            else { return nil }
            return SourceManager.SourceID(processID: processID, windowID: source.windowID)
        }
    }

    /// Brings back previews left off screen, for example when a display is unplugged.
    func rescueUnreachableWindows(screenFrames: [NSRect] = NSScreen.screens.map(\.frame)) {
        for window in activeWindows where !window.frame.isReachable(in: screenFrames) {
            window.setFrame(window.frame.ensureOnScreen(), display: true)
            logger.info("Moved a preview back onto a connected display")
        }
    }

    @discardableResult
    func createWindow(at frame: NSRect? = nil) throws -> NSWindow {
        do {
            let defaultSize = CGSize(
                width: Defaults[.defaultWindowWidth], height: Defaults[.defaultWindowHeight])
            let window = try windowServices.createWindow(
                defaultSize: defaultSize,
                windowCount: sessionWindowCounter,
                providedFrame: frame)

            configureWindow(window)
            previewSizeChanged(window)

            activeWindows.insert(window)
            sessionWindowCounter += 1

            window.orderFront(self)
            logger.info("Created new preview window: id=\(sessionWindowCounter)")
            return window
        } catch {
            logger.logError(error, context: "Failed to create preview window")
            throw WindowManagerError.windowCreationFailed
        }
    }

    /// Opens another preview of the same source beside this one.
    func duplicateWindow(_ window: NSWindow) {
        let source = windowCoordinators[window]?.selectedSource

        do {
            let copy = try createWindow(at: window.frame.offsetBy(dx: 25, dy: -25))
            if let source, let coordinator = windowCoordinators[copy] {
                previewManager.startSourcePreview(captureCoordinator: coordinator, source: source)
            }
        } catch {
            logger.logError(error, context: "Failed to duplicate preview window")
        }
    }

    /// Tells the preview's capture how many pixels it shows, so that its stream
    /// is no larger than that.
    func previewSizeChanged(_ window: NSWindow) {
        windowCoordinators[window]?.setPreviewPixelSize(Self.pixelSize(of: window))
    }

    static func pixelSize(of window: NSWindow) -> CGSize {
        let size = window.contentLayoutRect.size
        let scale = window.backingScaleFactor
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    /// The window is gone from the manager's lists at once, so that saving or
    /// cycling straight afterwards does not include it.
    func closeWindow(_ window: NSWindow) {
        guard activeWindows.remove(window) != nil else { return }
        window.orderOut(self)
        windowDelegates.removeValue(forKey: window)
        captureSubscriptions.removeValue(forKey: window)
        let coordinator = windowCoordinators.removeValue(forKey: window)

        // Ordering a window out does not make its view disappear, so stop the
        // capture and release the view here, however the close was requested.
        Task {
            await coordinator?.stopCapture()
            window.contentView = nil
            logger.debug("Window closed successfully")
        }
    }

    func handleWindowsOnLaunch() {
        hasHandledLaunch = true
        defer { followLayouts() }

        if let launchLayout = layoutManager.launchLayout {
            applyLayout(launchLayout)
            return
        }

        var restoredCount: Int = 0

        if Defaults[.restoreWindowsOnLaunch] {
            for saved in windowServices.windowStorage.savedWindows() {
                do {
                    try openSavedWindow(saved)
                    restoredCount += 1
                } catch {
                    logger.logError(error, context: "Failed to restore window \(restoredCount + 1)")
                }
            }
        }

        handleRestoreCompletion(restoredCount)
    }

    /// For a launch without permission: opens the saved previews once permission
    /// is granted, for instance from a preview's source list, rather than at the
    /// next launch.
    func handleWindowsWhenPermitted() {
        guard !hasHandledLaunch else { return }

        permissionSubscription = permissionManager.$permissionStatus
            .first { $0 == .granted }
            .sink { [weak self] _ in
                Task { @MainActor in
                    guard let self, !self.hasHandledLaunch else { return }
                    self.logger.info("Permission granted; opening the saved previews")
                    self.handleWindowsOnLaunch()
                }
            }
    }

    /// Saves the open previews, unless they were never restored: launching without
    /// permission, then quitting, would otherwise erase the saved ones.
    func handleWindowsOnQuit() {
        guard hasHandledLaunch else {
            logger.info("Keeping saved previews: they were not restored in this session")
            return
        }

        if Defaults[.saveWindowsOnQuit] {
            windowServices.windowStorage.storeWindows()
        }
    }

    func applyLayout(_ layout: Layout) {
        if Defaults[.closeWindowsOnApply] {
            closeAllWindows()
        }

        for saved in layout.windows {
            do {
                try openSavedWindow(saved)
            } catch {
                logger.logError(
                    error, context: "Failed to create window from layout '\(layout.name)'")
            }
        }
        logger.info("Applied window layout '\(layout.name)' with \(layout.windows.count) windows")
    }

    // MARK: - Private Methods

    private func openSavedWindow(_ saved: SavedWindow) throws {
        let window = try createWindow(at: saved.frame)

        if Defaults[.rememberPreviewSources], let source = saved.source {
            reattach(source, to: window)
        }
    }

    /// Looks for the saved window a few times, since its application may still be
    /// opening. If it does not appear, the preview offers the source list as usual.
    private func reattach(_ source: SavedSource, to window: NSWindow) {
        reattachesInProgress += 1
        Task {
            defer {
                reattachesInProgress -= 1
                followLayouts()
            }
            for attempt in 1...sourceSearchAttempts {
                // Stop if the preview was closed or the user chose something else.
                guard let coordinator = windowCoordinators[window],
                    coordinator.selectedSource == nil
                else { return }

                // A window just closed can stay listed, hidden, for a moment. So hidden
                // and minimized windows are only considered on the last attempt.
                let sources = (try? await sourceManager.filteredSources()) ?? []
                let candidates =
                    attempt < sourceSearchAttempts ? sources.filter(\.isOnScreen) : sources
                if let match = source.match(in: candidates) {
                    logger.info("Found '\(source.title)' again on attempt \(attempt)")
                    previewManager.startSourcePreview(
                        captureCoordinator: coordinator, source: match)
                    return
                }

                try? await Task.sleep(nanoseconds: sourceSearchInterval)
            }
            logger.info("Could not find '\(source.title)' again")
        }
    }

    // MARK: - Following Layouts

    private func setupFollowing() {
        // Windows appearing, going or being retitled.
        sourceManager.$sourceTitles
            .dropFirst()
            .sink { [weak self] _ in self?.followLayouts() }
            .store(in: &followSubscriptions)

        layoutManager.$layouts
            .dropFirst()
            .sink { [weak self] _ in
                // Published before the change, so look once it has been made.
                Task { @MainActor in self?.followLayouts() }
            }
            .store(in: &followSubscriptions)
    }

    /// Opens the previews of layouts that open with their windows, for the windows
    /// that are open now. One pass at a time; one asked for meanwhile follows it.
    func followLayouts() {
        guard !isFollowing else {
            needsFollowing = true
            return
        }

        isFollowing = true
        Task {
            repeat {
                needsFollowing = false
                await openFollowedPreviews()
            } while needsFollowing
            isFollowing = false
        }
    }

    private func openFollowedPreviews() async {
        let layouts = layoutManager.layouts.filter(\.opensWithWindows)
        guard hasHandledLaunch, reattachesInProgress == 0, !layouts.isEmpty else { return }

        // A failure is logged where the windows are listed, and this runs again on
        // the next change, so it is not logged here as well.
        guard let windows = try? await sourceManager.filteredSources() else { return }

        // A window that has gone may come back, and then gets its preview again.
        let listed = Set(windows.map(\.windowID))
        followedWindowIDs = followedWindowIDs.filter { listed.contains($0.value) }
        followedPreviews = followedPreviews.filter { activeWindows.contains($0.value) }

        let capturing = windowCoordinators.filter { $0.value.isCapturing }
        let openings = LayoutFollowing.openings(
            layouts: layouts, windows: windows,
            showing: Set(followedPreviews.filter { capturing[$0.value] != nil }.keys),
            previewed: Set(capturing.values.compactMap { $0.selectedSource?.windowID }),
            lastOpened: followedWindowIDs)

        for opening in openings {
            followedWindowIDs[opening.entry] = opening.window.windowID
            open(opening)
        }
    }

    /// Shows the window in the entry's preview. When "Close a preview when its
    /// capture stops" is off, that preview is still open, waiting, so it is used
    /// again rather than opening another.
    private func open(_ opening: LayoutFollowing.Opening<SCWindow>) {
        let window: NSWindow
        if let waiting = followedPreviews[opening.entry] {
            window = waiting
        } else {
            do {
                window = try createWindow(at: opening.saved.frame)
            } catch {
                logger.logError(error, context: "Failed to open a preview for a layout")
                return
            }
            followedPreviews[opening.entry] = window
        }

        guard let coordinator = windowCoordinators[window] else { return }
        previewManager.startSourcePreview(captureCoordinator: coordinator, source: opening.window)
        logger.info("Opened a layout's preview for '\(opening.window.title ?? "untitled")'")
    }

    private func createDefaultWindow() {
        do {
            try createWindow()
        } catch {
            logger.logError(error, context: "Failed to create default window")
        }
    }

    private func configureWindow(_ window: NSWindow) {
        windowServices.windowConfiguration.applyConfiguration(
            to: window, hasShadow: Defaults[.windowShadowEnabled])
        setupWindowDelegate(for: window)
        setupWindowContent(window)
    }

    private func setupWindowDelegate(for window: NSWindow) {
        let delegate = WindowDelegate(windowManager: self)
        windowDelegates[window] = delegate
        window.delegate = delegate
        logger.debug("Window delegate configured: id=\(sessionWindowCounter)")
    }

    private func setupWindowContent(_ window: NSWindow) {
        let captureCoordinator = CaptureCoordinator(
            sourceManager: sourceManager
        )
        windowCoordinators[window] = captureCoordinator
        captureSubscriptions[window] = captureCoordinator.$isCapturing
            .dropFirst()
            .removeDuplicates()
            .filter { !$0 }
            .sink { [weak self] _ in
                // Published before the change, so look once it has been made.
                Task { @MainActor in self?.followLayouts() }
            }

        let contentView = PreviewView(
            previewManager: previewManager,
            sourceManager: sourceManager,
            captureCoordinator: captureCoordinator,
            onClose: { [weak self, weak window] in
                guard let window = window else { return }
                self?.closeWindow(window)
            },
            onDuplicate: { [weak self, weak window] in
                guard let window = window else { return }
                self?.duplicateWindow(window)
            }
        )
        window.contentView = NSHostingView(rootView: contentView)
    }

    private func closeAllWindows() {
        let windowsToClose = activeWindows
        for window in windowsToClose {
            closeWindow(window)
        }
    }

    private func handleRestoreCompletion(_ restoredCount: Int) {
        // Previews opened while waiting for permission make a default one unneeded.
        if restoredCount == 0 && Defaults[.createOnLaunch] && activeWindows.isEmpty {
            logger.info("No windows restored, creating default window")
            createDefaultWindow()
        } else {
            logger.info("Successfully restored \(restoredCount) windows")
        }
    }
}

// MARK: - Window Delegate

private final class WindowDelegate: NSObject, NSWindowDelegate {
    private weak var windowManager: WindowManager?

    init(windowManager: WindowManager) {
        self.windowManager = windowManager
        super.init()
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        windowManager?.closeWindow(window)
    }

    func windowDidResize(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        windowManager?.previewSizeChanged(window)
    }

    /// Moving to a display with another scale changes the pixels a preview shows.
    func windowDidChangeBackingProperties(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        windowManager?.previewSizeChanged(window)
    }
}

// MARK: - Supporting Types

enum WindowManagerError: LocalizedError {
    case windowCreationFailed

    var errorDescription: String? {
        switch self {
        case .windowCreationFailed:
            return "Failed to create window with valid configuration"
        }
    }
}

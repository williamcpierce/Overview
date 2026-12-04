/*
 Source/Services/SourceFocusService.swift
 Overview

 Brings a source window to the front, by window or by title: the window itself
 where Accessibility permission allows, and its application in any case.
*/

import Defaults
import ScreenCaptureKit

final class SourceFocusService {
    // Dependencies
    private let logger = AppLogger.sources
    private let sourceWindows: SourceWindowService

    init(sourceWindows: SourceWindowService) {
        self.sourceWindows = sourceWindows
    }

    // MARK: - Public Methods

    func focusSource(source: SCWindow) {
        guard let processID: pid_t = source.owningApplication?.processID else {
            logger.warning("No process ID found for source: '\(source.title ?? "untitled")'")
            return
        }

        logger.debug("Focusing source: '\(source.title ?? "untitled")', processID=\(processID)")

        let success: Bool =
            raise(SourceWindow(source)) == .switchedDesktop || activateProcess(processID)

        if success {
            logger.info("Source successfully focused: '\(source.title ?? "untitled")'")
        } else {
            logger.error("Source focus failed: processID=\(processID)")
        }
    }

    func focusSource(withTitle title: String) -> Bool {
        logger.debug("Processing title-based focus request: '\(title)'")

        guard let match = findWindow(forSourceTitle: title) else {
            logger.warning("No application found for source window: '\(title)'")
            return false
        }

        let success: Bool =
            raise(match.window) == .switchedDesktop || activate(match.application)

        if success {
            logger.info("Title-based focus successful: '\(title)'")
        } else {
            logger.error("Title-based focus failed: '\(title)'")
        }

        return success
    }

    /// The process owning a window with exactly this title, or failing that the
    /// application with exactly this name.
    static func processID(matching title: String, in windows: [[CFString: Any]]) -> pid_t? {
        target(matching: title, in: windows)?.processID
    }

    /// The window with exactly this title, or failing that the application with
    /// exactly this name, whose own choice of window is then left to it.
    static func target(
        matching title: String, in windows: [[CFString: Any]]
    ) -> (processID: pid_t, window: SourceWindow?)? {
        guard !title.isEmpty else { return nil }

        if let match = windows.first(where: { $0[kCGWindowName] as? String == title }),
            let processID = match[kCGWindowOwnerPID] as? pid_t
        {
            let window = (match[kCGWindowNumber] as? Int).map { number in
                SourceWindow(
                    processID: processID, windowID: CGWindowID(number), title: title,
                    frame: (match[kCGWindowBounds] as? NSDictionary).flatMap {
                        CGRect(dictionaryRepresentation: $0 as CFDictionary)
                    })
            }
            return (processID, window)
        }

        // Only ordinary windows count by name, not menu bar items and the like.
        let named = windows.first {
            $0[kCGWindowOwnerName] as? String == title && $0[kCGWindowLayer] as? Int == 0
        }
        return (named?[kCGWindowOwnerPID] as? pid_t).map { ($0, nil) }
    }

    // MARK: - Private Methods

    /// Unless the window's desktop was switched to, which leaves its application
    /// active already, the application is activated next whatever happened here.
    private func raise(_ window: SourceWindow?) -> RaiseResult {
        guard Defaults[.switchesToExactWindow], let window else { return .failed }
        let result = sourceWindows.raise(window)
        if result == .failed {
            logger.debug("Switching to the application of window \(window.windowID) only")
        }
        return result
    }

    private func findWindow(
        forSourceTitle title: String
    ) -> (application: NSRunningApplication, window: SourceWindow?)? {
        let options = CGWindowListOption(arrayLiteral: .optionAll)
        let sourceList =
            CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[CFString: Any]] ?? []

        logger.debug("Searching \(sourceList.count) source windows for title match: '\(title)'")

        guard let match = Self.target(matching: title, in: sourceList) else {
            logger.warning("No matching source window found: '\(title)'")
            return nil
        }
        let sourcePID = match.processID

        // Resolve by PID directly: `NSWorkspace.runningApplications` can omit
        // processes that the window server (and ScreenCaptureKit) still report.
        guard let runningApp = NSRunningApplication(processIdentifier: sourcePID) else {
            logger.warning("No running application for pid=\(sourcePID), title: '\(title)'")
            return nil
        }

        logger.debug(
            "Found application: '\(runningApp.localizedName ?? "unknown")', pid=\(sourcePID)")
        return (runningApp, match.window)
    }

    private func activateProcess(_ processID: pid_t) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: processID) else {
            logger.error("Invalid process ID: \(processID)")
            return false
        }
        return activate(app)
    }

    /// Brings another application to the front.
    ///
    /// Since macOS 14 activation is cooperative: the active app must hand
    /// activation to the target via `activate(from:options:)`. The legacy
    /// `activate()` still worked on macOS 26 but is refused on macOS 27.
    private func activate(_ app: NSRunningApplication) -> Bool {
        if #available(macOS 14.0, *) {
            NSApp.activate()

            if app.activate(from: .current, options: []) {
                return true
            }

            logger.debug(
                "Cooperative activation refused (overviewActive=\(NSApp.isActive)), yielding")
            NSApp.yieldActivation(to: app)
            return app.activate()
        }

        NSApp.activate(ignoringOtherApps: true)
        return app.activate()
    }
}

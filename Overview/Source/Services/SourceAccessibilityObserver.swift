/*
 Source/Services/SourceAccessibilityObserver.swift
 Overview

 Tells Overview as soon as something changes in a previewed application's
 windows: which one is in use, or one opening, closing, being renamed, moved,
 resized, minimized or restored. Only applications with a preview are watched.
 Without Accessibility permission nothing is, and polling and application
 activation tell Overview the same, later.
*/

import AppKit
import ApplicationServices

/// Not main actor isolated, since macOS calls it from C; it is only ever used
/// on the main thread, where its observers are scheduled.
final class SourceAccessibilityObserver {
    enum Change {
        /// A different window of an application is in use.
        case focus
        /// A window opened, closed, or changed its title, frame or minimized state.
        case windows
    }

    // Dependencies
    private let logger = AppLogger.sources

    // Actions
    /// Called on the main thread.
    var onChange: (Change) -> Void = { _ in }

    // Private State
    private var observers: [pid_t: AXObserver] = [:]

    private static let applicationNotifications = [
        kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
        kAXWindowCreatedNotification,
    ]

    /// Delivered for each window, so registered on each one.
    private static let windowNotifications = [
        kAXUIElementDestroyedNotification, kAXTitleChangedNotification,
        kAXWindowMovedNotification, kAXWindowResizedNotification,
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
    ]

    deinit {
        for processID in Array(observers.keys) {
            stop(processID)
        }
    }

    // MARK: - Public Methods

    /// Watches exactly these processes from now on.
    func observe(processIDs: Set<pid_t>) {
        let wanted = AccessibilityPermission.isGranted ? processIDs : []

        for processID in Set(observers.keys).subtracting(wanted) {
            stop(processID)
        }
        for processID in wanted.subtracting(observers.keys) {
            start(processID)
        }
    }

    var observedProcessIDs: Set<pid_t> { Set(observers.keys) }

    // MARK: - Private Methods

    private func start(_ processID: pid_t) {
        var created: AXObserver?
        guard AXObserverCreate(processID, Self.callback, &created) == .success,
            let observer = created
        else {
            logger.warning("Could not observe the windows of process \(processID)")
            return
        }

        let application = AXUIElementCreateApplication(processID)
        let context = Unmanaged.passUnretained(self).toOpaque()
        for notification in Self.applicationNotifications {
            AXObserverAddNotification(observer, application, notification as CFString, context)
        }
        for window in SourceWindowService.windows(of: application) {
            addWindowNotifications(observer: observer, window: window)
        }

        CFRunLoopAddSource(
            CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[processID] = observer
        logger.debug("Observing the windows of process \(processID)")
    }

    private func stop(_ processID: pid_t) {
        guard let observer = observers.removeValue(forKey: processID) else { return }
        CFRunLoopRemoveSource(
            CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        logger.debug("Stopped observing the windows of process \(processID)")
    }

    /// Registering twice is refused by macOS, harmlessly.
    private func addWindowNotifications(observer: AXObserver, window: AXUIElement) {
        let context = Unmanaged.passUnretained(self).toOpaque()
        for notification in Self.windowNotifications {
            AXObserverAddNotification(observer, window, notification as CFString, context)
        }
    }

    private func handle(observer: AXObserver, element: AXUIElement, notification: String) {
        switch notification {
        case kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification:
            onChange(.focus)
        case kAXWindowCreatedNotification:
            addWindowNotifications(observer: observer, window: element)
            onChange(.windows)
        default:
            onChange(.windows)
        }
    }

    /// A C function, so it cannot capture anything: the observer comes back as
    /// the context it was registered with.
    private static let callback: AXObserverCallback = { observer, element, notification, context in
        guard let context else { return }
        let service = Unmanaged<SourceAccessibilityObserver>.fromOpaque(context)
            .takeUnretainedValue()
        service.handle(observer: observer, element: element, notification: notification as String)
    }
}

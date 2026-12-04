/*
 Source/Services/SourceWindowService.swift
 Overview

 Acts on one source window through the Accessibility API: raising it, telling
 which window of an application is in use and whether one is minimized, and
 minimizing, closing or taking it in or out of full screen. Without Accessibility permission
 every call does nothing and says so, returning false or nil.

 An application lists its windows on the current desktop only. A window on
 another desktop, such as a full screen one, is found by `OtherDesktopWindows`
 instead, and can then be acted on like any other; switching to it goes through
 `SkyLightFocus`, which shows its desktop.
*/

import AppKit
import ApplicationServices
import ScreenCaptureKit

/// The window server's number for an Accessibility window element. Private, but
/// used by window managers on macOS for many years (AltTab, Rectangle, yabai),
/// and the only exact link between the two APIs. Where it fails, windows are
/// matched by title and frame instead.
@_silgen_name("_AXUIElementGetWindow")
private func axUIElementGetWindow(
    _ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>
) -> AXError

/// What is known about a source window, enough to find it again.
struct SourceWindow: Equatable {
    let processID: pid_t
    let windowID: CGWindowID
    var title: String?
    var frame: CGRect?

    init(processID: pid_t, windowID: CGWindowID, title: String? = nil, frame: CGRect? = nil) {
        self.processID = processID
        self.windowID = windowID
        self.title = title
        self.frame = frame
    }

    init?(_ window: SCWindow) {
        guard let processID = window.owningApplication?.processID else { return nil }
        self.init(
            processID: processID, windowID: window.windowID, title: window.title,
            frame: window.frame)
    }
}

/// How a window was brought forward.
enum RaiseResult: Equatable {
    /// Raised within its application, which still has to be activated.
    case raised
    /// On another desktop: switched there, with the window in front and its
    /// application active. Activating the application now could show another
    /// of its windows instead.
    case switchedDesktop
    /// Not found, or refused: only its application can be activated.
    case failed
}

/// What the source window menu of a preview can do to its window.
enum SourceWindowAction: CaseIterable {
    case minimize
    case restore
    case toggleFullScreen
    case close
}

/// What a source window is doing and allows, for its preview's menu.
struct SourceWindowState: Equatable {
    var isMinimized = false
    var isFullScreen = false
    var canMinimize = true
    var canToggleFullScreen = true
    var canClose = true

    /// A full screen window cannot be minimized: macOS disables its minimize
    /// button, and setting the attribute does nothing.
    func allows(_ action: SourceWindowAction) -> Bool {
        switch action {
        case .minimize: return !isMinimized && !isFullScreen && canMinimize
        case .restore: return isMinimized
        case .toggleFullScreen: return !isMinimized && canToggleFullScreen
        case .close: return canClose
        }
    }
}

final class SourceWindowService {
    // Dependencies
    private let logger = AppLogger.sources

    // MARK: - Public Methods

    /// Makes the window its application's main window and brings it in front of
    /// the application's others, restoring it first if it is minimized. A window
    /// on another desktop is switched to, desktop and all.
    func raise(_ window: SourceWindow) -> RaiseResult {
        guard let found = find(window) else { return .failed }

        if found.isOnCurrentDesktop {
            if Self.bool(found.element, kAXMinimizedAttribute) == true {
                set(found.element, kAXMinimizedAttribute, kCFBooleanFalse)
            }
            set(found.element, kAXMainAttribute, kCFBooleanTrue)
        } else {
            guard
                SkyLightFocus.bringForward(processID: window.processID, windowID: window.windowID)
            else {
                logger.warning(
                    "Could not switch to window \(window.windowID) on another desktop "
                        + "(available: \(SkyLightFocus.isAvailable))")
                return .failed
            }
        }

        let result = AXUIElementPerformAction(found.element, kAXRaiseAction as CFString)
        guard found.isOnCurrentDesktop else {
            // The switch already brought it forward; the raise only makes sure it
            // is in front of its application's other windows there.
            logger.info(
                "Switched to the desktop of window \(window.windowID) (raise: \(result.rawValue))")
            return .switchedDesktop
        }
        guard result == .success else {
            logger.warning("Could not raise window \(window.windowID): \(result.rawValue)")
            return .failed
        }

        logger.debug("Raised window \(window.windowID)")
        return .raised
    }

    @discardableResult
    func perform(_ action: SourceWindowAction, on window: SourceWindow) -> Bool {
        guard let element = find(window)?.element else { return false }

        let succeeded: Bool
        switch action {
        case .minimize:
            succeeded = set(element, kAXMinimizedAttribute, kCFBooleanTrue)
        case .restore:
            succeeded = set(element, kAXMinimizedAttribute, kCFBooleanFalse)
        case .toggleFullScreen:
            let isFullScreen = Self.bool(element, Self.fullScreenAttribute) ?? false
            succeeded = set(
                element, Self.fullScreenAttribute,
                isFullScreen ? kCFBooleanFalse : kCFBooleanTrue)
        case .close:
            guard let button = Self.element(element, kAXCloseButtonAttribute) else {
                logger.warning("Window \(window.windowID) has no close button")
                return false
            }
            succeeded = AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
        }

        if succeeded {
            logger.info("Source window action \(action) on window \(window.windowID)")
        } else {
            logger.warning("Source window action \(action) failed on window \(window.windowID)")
        }
        return succeeded
    }

    /// What the window is doing and allows, or nil if it cannot be found. Asks
    /// its application, so call it off the main thread.
    func state(of window: SourceWindow) -> SourceWindowState? {
        guard let element = find(window)?.element else { return nil }
        let closeButton = Self.element(element, kAXCloseButtonAttribute)
        return SourceWindowState(
            isMinimized: Self.bool(element, kAXMinimizedAttribute) == true,
            isFullScreen: Self.bool(element, Self.fullScreenAttribute) == true,
            canMinimize: Self.isSettable(element, kAXMinimizedAttribute),
            canToggleFullScreen: Self.isSettable(element, Self.fullScreenAttribute),
            canClose: closeButton.map { Self.bool($0, kAXEnabledAttribute) != false } ?? false)
    }

    /// Whether the window is minimized, or nil if that cannot be told. Only
    /// listed windows are asked: a minimized window is always listed, and this
    /// is checked often, too often to search for windows on other desktops.
    func isMinimized(_ window: SourceWindow) -> Bool? {
        listedElement(for: window).flatMap { Self.bool($0, kAXMinimizedAttribute) }
    }

    /// The main window of an application, which is the one in use: a sheet or
    /// panel in front of it does not become main.
    static func mainWindowID(of processID: pid_t) -> CGWindowID? {
        guard AccessibilityPermission.isGranted else { return nil }
        let application = AXUIElementCreateApplication(processID)
        let window =
            element(application, kAXMainWindowAttribute)
            ?? element(application, kAXFocusedWindowAttribute)
        return window.flatMap(windowID(of:))
    }

    /// Where the window server has a window now, in its own coordinates.
    static func currentFrame(of windowID: CGWindowID) -> CGRect? {
        let info =
            CGWindowListCopyWindowInfo(.optionIncludingWindow, windowID) as? [[CFString: Any]]
        guard let bounds = info?.first?[kCGWindowBounds] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: bounds as CFDictionary)
    }

    static func windowID(of element: AXUIElement) -> CGWindowID? {
        var windowID: CGWindowID = 0
        guard axUIElementGetWindow(element, &windowID) == .success, windowID != 0 else {
            return nil
        }
        return windowID
    }

    /// Every window an application lists, which is those on the current desktop.
    static func windows(of application: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &value)
                == .success,
            let windows = value as? [AXUIElement]
        else { return [] }
        return windows
    }

    // MARK: - Private Methods

    /// Not declared by the SDK, but every standard window has it.
    private static let fullScreenAttribute = "AXFullScreen"

    /// The window's element, from those its application lists or, failing that,
    /// on another desktop. Only a window the window server still has is looked
    /// for elsewhere, so that a closed window does not cost a search.
    private func find(_ window: SourceWindow) -> (element: AXUIElement, isOnCurrentDesktop: Bool)? {
        if let element = listedElement(for: window) {
            return (element, true)
        }
        guard AccessibilityPermission.isGranted, Self.currentFrame(of: window.windowID) != nil,
            let element = OtherDesktopWindows.element(
                processID: window.processID, windowID: window.windowID)
        else { return nil }
        logger.debug("Found window \(window.windowID) on another desktop")
        return (element, false)
    }

    private func listedElement(for window: SourceWindow) -> AXUIElement? {
        guard AccessibilityPermission.isGranted else {
            logger.debug("No Accessibility permission to find window \(window.windowID)")
            return nil
        }

        let application = AXUIElementCreateApplication(window.processID)
        let elements = Self.windows(of: application)
        let candidates = elements.map { element in
            AccessibilityWindowMatch.Candidate(
                windowID: Self.windowID(of: element),
                title: Self.string(element, kAXTitleAttribute),
                frame: Self.frame(of: element))
        }

        let match = AccessibilityWindowMatch(
            windowID: window.windowID, title: window.title, frame: window.frame)
        guard let index = match.index(in: candidates) else {
            logger.debug(
                "Window \(window.windowID) not among \(elements.count) Accessibility windows")
            return nil
        }
        return elements[index]
    }

    @discardableResult
    private func set(_ element: AXUIElement, _ attribute: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(element, attribute as CFString, value) == .success
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success
        else { return nil }
        return value
    }

    private static func isSettable(_ element: AXUIElement, _ attribute: String) -> Bool {
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(element, attribute as CFString, &settable)
            == .success && settable.boolValue
    }

    private static func bool(_ element: AXUIElement, _ attribute: String) -> Bool? {
        value(element, attribute) as? Bool
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        value(element, attribute) as? String
    }

    /// Checked by type, since a cast to a Core Foundation type always succeeds.
    private static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = value(element, attribute), CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return unsafeBitCast(value, to: AXUIElement.self)
    }

    private static func axValue(_ element: AXUIElement, _ attribute: String) -> AXValue? {
        guard let value = value(element, attribute), CFGetTypeID(value) == AXValueGetTypeID()
        else { return nil }
        return unsafeBitCast(value, to: AXValue.self)
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = axValue(element, kAXPositionAttribute),
            let extent = axValue(element, kAXSizeAttribute),
            AXValueGetValue(position, .cgPoint, &origin),
            AXValueGetValue(extent, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }
}

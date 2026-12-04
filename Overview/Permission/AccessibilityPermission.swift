/*
 Permission/AccessibilityPermission.swift
 Overview

 Whether Overview may use the Accessibility API, which it needs to act on one
 window rather than a whole application: raising it, knowing which window of an
 application is in use, and minimizing, closing or moving it.
*/

import ApplicationServices
import AppKit

enum AccessibilityPermission {
    /// Asks without prompting, so it is cheap enough to ask before each use. A
    /// change in System Settings shows here at once, without a relaunch.
    static var isGranted: Bool { AXIsProcessTrusted() }

    /// Shows macOS's prompt, which offers to open System Settings. macOS shows it
    /// only the first time an application asks (#312), so the setup flow also
    /// offers to open System Settings directly.
    @discardableResult
    static func request() -> Bool {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    static func openSystemSettings() {
        guard
            let url = URL(
                string:
                    "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        else { return }
        NSWorkspace.shared.open(url)
    }

    /// How long a call to another application may take before it is given up.
    /// The default is six seconds, and a busy or hung game client would hold the
    /// main thread for all of it.
    static let messagingTimeout: Float = 0.5

    /// Applies `messagingTimeout` to every element, which setting it on the
    /// system-wide element does.
    static func limitMessagingTime() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), messagingTimeout)
    }
}

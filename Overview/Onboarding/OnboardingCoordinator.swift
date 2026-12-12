/*
 Onboarding/OnboardingCoordinator.swift
 Overview

 The setup window, which asks for Screen Recording and Accessibility
 permission. Both are required to continue.
*/

import ScreenCaptureKit
import SwiftUI

@MainActor
final class OnboardingCoordinator: ObservableObject {
    // Dependencies
    private let logger = AppLogger.interface
    private let isAccessibilityGranted: () -> Bool
    private let canListWindows: () async -> Bool
    private let askForScreenRecording: () -> Void

    // Actions
    /// Told whether both permissions are granted, whenever either is checked.
    var onPermissionStatusChanged: ((Bool) -> Void)?

    // Private State
    private var onboardingWindow: NSWindow?
    private var continuationHandler: CheckedContinuation<Void, Never>?
    private var permissionCheckTimer: Timer?
    /// Screen Recording is checked by listing windows, which can itself prompt,
    /// so only once it has been asked for. Accessibility is checked from the start.
    private var isCheckingScreenRecording = false
    /// Listing windows can wait a long time, for instance while macOS's Screen
    /// Recording prompt is open, so only one check is made at a time.
    private var isListingWindows = false
    private var hasRequestedAccessibility = false

    // Published State
    @Published var screenRecordingPermission: PermissionStatus = .denied
    @Published var accessibilityPermission: PermissionStatus = .denied

    /// The parameters let tests stand in for macOS, so that no prompt appears.
    init(
        isAccessibilityGranted: @escaping () -> Bool = { AccessibilityPermission.isGranted },
        canListWindows: @escaping () async -> Bool = OnboardingCoordinator.canListWindows,
        askForScreenRecording: @escaping () -> Void = { CGRequestScreenCaptureAccess() }
    ) {
        self.isAccessibilityGranted = isAccessibilityGranted
        self.canListWindows = canListWindows
        self.askForScreenRecording = askForScreenRecording
    }

    /// Screen Recording is granted when ScreenCaptureKit will list windows.
    nonisolated static func canListWindows() async -> Bool {
        (try? await SCShareableContent.current) != nil
    }

    var hasAllPermissions: Bool {
        screenRecordingPermission == .granted && accessibilityPermission == .granted
    }

    func startOnboarding() async {
        NSApp.setActivationPolicy(.regular)

        // Granted earlier, for instance before an update that added Accessibility.
        if CGPreflightScreenCaptureAccess() {
            screenRecordingPermission = .granted
        }
        accessibilityPermission = isAccessibilityGranted() ? .granted : .denied
        startPermissionMonitoring()

        await withCheckedContinuation { continuation in
            continuationHandler = continuation
            createOnboardingWindow()
        }

        stopPermissionMonitoring()
        NSApp.setActivationPolicy(.accessory)
    }

    private func createOnboardingWindow() {
        guard onboardingWindow == nil else { return }

        let onboardingView = OnboardingView(coordinator: self).cornerRadius(8)
        let hostingView = NSHostingView(rootView: onboardingView)

        let window = OnboardingWindow(
            contentRect: NSRect(
                x: 0, y: 0, width: OnboardingView.size.width, height: OnboardingView.size.height),
            styleMask: [.fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.contentView = hostingView
        window.isMovableByWindowBackground = true
        window.center()
        window.isReleasedWhenClosed = false

        self.onboardingWindow = window

        DispatchQueue.main.async { [weak self] in
            self?.onboardingWindow?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }

        logger.debug("Onboarding window created")
    }

    func requestScreenRecordingPermission() {
        logger.debug("Requesting screen recording permission")
        isCheckingScreenRecording = true
        startPermissionMonitoring()

        // Asks macOS to show its prompt and add Overview to the Screen Recording
        // list. Querying shareable content alone does not reliably do either.
        askForScreenRecording()
        checkScreenRecording()
    }

    func requestAccessibilityPermission() {
        logger.debug("Requesting Accessibility permission")
        startPermissionMonitoring()

        if isAccessibilityGranted() {
            accessibilityPermission = .granted
        } else if hasRequestedAccessibility {
            // macOS prompts only the first time, so after that go to the list itself.
            AccessibilityPermission.openSystemSettings()
        } else {
            hasRequestedAccessibility = true
            AccessibilityPermission.request()
        }
    }

    func openAccessibilityPreferences() {
        logger.debug("Opening Accessibility preferences")
        AccessibilityPermission.openSystemSettings()
    }

    func openScreenRecordingPreferences() {
        logger.debug("Opening screen recording preferences")
        guard
            let url = URL(
                string:
                    "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        else {
            logger.error("Failed to create screen recording preferences URL")
            return
        }
        NSWorkspace.shared.open(url)
    }

    func completeOnboarding() {
        logger.info("Completing onboarding flow")
        stopPermissionMonitoring()

        onboardingWindow?.close()
        onboardingWindow = nil

        continuationHandler?.resume(returning: ())
        continuationHandler = nil
    }

    // MARK: - Permission Monitoring

    private func startPermissionMonitoring() {
        guard permissionCheckTimer == nil else { return }

        // In the common modes, so that checks go on while a control is tracking.
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.checkPermissions() }
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionCheckTimer = timer
    }

    private func stopPermissionMonitoring() {
        permissionCheckTimer?.invalidate()
        permissionCheckTimer = nil
    }

    /// Runs twice a second while the setup window waits, so it logs only changes.
    /// Accessibility is read every time, without waiting for the Screen Recording
    /// check: macOS can hold that one back, and Accessibility granted meanwhile
    /// would otherwise not show until Overview was opened again.
    private func checkPermissions() {
        let accessibility: PermissionStatus = isAccessibilityGranted() ? .granted : .denied
        if accessibilityPermission != accessibility {
            accessibilityPermission = accessibility
            logger.info("Accessibility permission is now \(accessibility)")
        }
        reportPermissionStatus()

        if isCheckingScreenRecording {
            checkScreenRecording()
        }
    }

    /// Lists windows in the background, unless a check is already under way.
    private func checkScreenRecording() {
        guard !isListingWindows else { return }
        isListingWindows = true

        Task {
            let screenRecording: PermissionStatus = await canListWindows() ? .granted : .denied
            isListingWindows = false
            if screenRecordingPermission != screenRecording {
                screenRecordingPermission = screenRecording
                logger.info("Screen recording permission is now \(screenRecording)")
            }
            reportPermissionStatus()
        }
    }

    private func reportPermissionStatus() {
        onPermissionStatusChanged?(hasAllPermissions)

        if hasAllPermissions {
            stopPermissionMonitoring()
        }
    }
}

// A window without a title bar cannot become key by default, which leaves its
// buttons drawn in the inactive style and hard to read in light mode.
final class OnboardingWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

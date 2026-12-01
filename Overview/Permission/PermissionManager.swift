/*
 Permission/PermissionManager.swift
 Overview

 Whether Overview may record the screen, and asking for it through the setup
 flow when it may not.
*/

import CoreGraphics
import ScreenCaptureKit
import SwiftUI

@MainActor
final class PermissionManager: ObservableObject {
    // Dependencies
    private let logger = AppLogger.capture
    private let onboardingCoordinator: OnboardingCoordinator

    // Private State
    private var pendingRequest: Task<Void, Error>?
    private let accessCheck: (() async throws -> Void)?

    // Published State
    @Published private(set) var permissionStatus: PermissionStatus = .unknown {
        didSet {
            if oldValue != permissionStatus {
                logger.info("Permission status changed: \(permissionStatus)")
            }
        }
    }

    /// - Parameter accessCheck: Replaces the system permission check and setup
    ///   flow. Tests use it so that no prompts or setup windows appear.
    init(accessCheck: (() async throws -> Void)? = nil) {
        self.accessCheck = accessCheck
        self.onboardingCoordinator = OnboardingCoordinator()
        self.onboardingCoordinator.onPermissionStatusChanged = { [weak self] hasPermission in
            self?.permissionStatus = hasPermission ? .granted : .denied
        }
        logger.debug("Initializing permission manager")
    }

    // MARK: - Public Methods

    /// Returns once screen recording is allowed, showing the setup flow if needed.
    /// Callers that arrive while a request is open wait for the same answer.
    func ensurePermission() async throws {
        if permissionStatus == .granted {
            return
        }

        if let pendingRequest {
            return try await pendingRequest.value
        }

        let request = Task { try await requestPermission() }
        pendingRequest = request
        defer { pendingRequest = nil }
        try await request.value
    }

    // MARK: - Private Methods

    private func requestPermission() async throws {
        if let accessCheck {
            try await accessCheck()
            permissionStatus = .granted
            return
        }

        if CGPreflightScreenCaptureAccess() {
            permissionStatus = .granted
            return
        }

        logger.info("Launching setup flow")
        await onboardingCoordinator.startOnboarding()
        try? await Task.sleep(nanoseconds: 500_000_000)
        await refreshPermissionStatus()

        if permissionStatus != .granted {
            throw PermissionError.permissionDenied
        }
    }

    private func refreshPermissionStatus() async {
        do {
            _ = try await SCShareableContent.current
            permissionStatus = .granted
        } catch {
            permissionStatus = .denied
            logger.info("Screen recording permission still denied: \(error.localizedDescription)")
        }
    }
}

// MARK: - Support Types

/// Whether Overview may record the screen. Shared by the setup flow.
enum PermissionStatus: Equatable {
    case unknown
    case denied
    case granted
}

// MARK: - Permission Error

enum PermissionError: LocalizedError {
    case permissionDenied

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Screen recording permission was denied"
        }
    }
}

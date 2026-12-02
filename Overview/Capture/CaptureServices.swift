/*
 Capture/CaptureServices.swift
 Overview

 Lists the windows that can be captured, and starts and reconfigures streams.
*/

import ScreenCaptureKit

@MainActor
final class CaptureServices {
    // Dependencies
    private let configService: CaptureConfigurationService
    private let logger = AppLogger.capture

    // Singleton
    static let shared = CaptureServices()

    private init() {
        self.configService = CaptureConfigurationService()
        logger.debug("Initializing capture services")
    }

    // MARK: - Public Interface

    /// Every window ScreenCaptureKit offers, on screen or not.
    func availableSources() async throws -> [SCWindow] {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(
                false, onScreenWindowsOnly: false)
            return content.windows
        } catch {
            logger.logError(error, context: "Failed to get source windows")
            throw error
        }
    }

    func startCapture(
        source: SCWindow,
        capturesAudio: Bool,
        engine: CaptureEngine,
        frameRate: Double,
        size: CGSize
    ) async throws -> AsyncThrowingStream<CapturedFrame, Error> {
        let (config, filter) = configService.createConfiguration(
            source, capturesAudio: capturesAudio, frameRate: frameRate, size: size)
        return engine.startCapture(configuration: config, filter: filter)
    }

    func updateStreamConfiguration(
        source: SCWindow,
        capturesAudio: Bool,
        stream: SCStream?,
        frameRate: Double,
        size: CGSize
    ) async throws {
        try await configService.updateConfiguration(
            stream, source, capturesAudio: capturesAudio, frameRate: frameRate, size: size)
    }
}

/*
 Capture/Services/CaptureConfigurationService.swift
 Overview

 Builds and updates a stream's configuration: its size, frame rate, audio and
 the window it captures.
*/

import ScreenCaptureKit

final class CaptureConfigurationService {
    private let logger = AppLogger.capture

    func createConfiguration(
        _ source: SCWindow, capturesAudio: Bool, frameRate: Double, size: CGSize
    ) -> (SCStreamConfiguration, SCContentFilter) {
        logger.debug(
            "Creating configuration for window: '\(source.title ?? "unknown")', frameRate: \(frameRate)"
        )

        let config = Self.streamConfiguration(
            capturesAudio: capturesAudio, frameRate: frameRate, size: size)
        let filter = SCContentFilter(desktopIndependentWindow: source)

        logger.info("Configuration created successfully")
        return (config, filter)
    }

    /// A stream's settings, apart from the window it captures.
    static func streamConfiguration(capturesAudio: Bool, frameRate: Double, size: CGSize)
        -> SCStreamConfiguration
    {
        let config = SCStreamConfiguration()
        config.width = Int(size.width)
        config.height = Int(size.height)
        // In seconds, so that a rate below one a second is a longer interval.
        config.minimumFrameInterval = CMTime(seconds: 1 / frameRate, preferredTimescale: 600)
        config.queueDepth = 3
        config.showsCursor = false

        // Audio only drives a meter, so one low-rate channel is plenty. A window's
        // stream carries the audio of the window's application.
        config.capturesAudio = capturesAudio
        config.sampleRate = 16_000
        config.channelCount = 1
        config.excludesCurrentProcessAudio = true
        return config
    }

    func updateConfiguration(
        _ stream: SCStream?, _ source: SCWindow, capturesAudio: Bool, frameRate: Double,
        size: CGSize
    ) async throws {
        logger.debug("Updating stream configuration: frameRate=\(frameRate)")

        guard let stream: SCStream = stream else {
            logger.warning("Cannot update configuration: stream is nil")
            return
        }

        let (config, filter) = createConfiguration(
            source, capturesAudio: capturesAudio, frameRate: frameRate, size: size)

        do {
            try await stream.updateConfiguration(config)
            try await stream.updateContentFilter(filter)
            logger.info("Stream configuration updated successfully")
        } catch {
            logger.logError(error, context: "Failed to update stream")
            throw error
        }
    }
}

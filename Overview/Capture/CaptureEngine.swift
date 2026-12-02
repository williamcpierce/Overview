/*
 Capture/CaptureEngine.swift
 Overview

 Owns one ScreenCaptureKit stream and turns its sample buffers into frames and
 audio levels.

 This file includes code derived from Apple Inc.'s ScreenRecorder code sample,
 which is licensed under the MIT License. See LICENSE.md for details.
*/

import ScreenCaptureKit

/// Owns one `SCStream`. Used from the main actor; frames arrive on a private queue
/// and reach the caller through the returned stream. Audio levels arrive on
/// another and are passed to `onAudioLevels` on the main actor.
@MainActor
final class CaptureEngine {
    // Dependencies
    private let logger = AppLogger.capture

    // Public State
    /// Called with the level of each band of frequency, from 0 to 1, for each
    /// buffer of audio that is not silent, while the stream captures audio.
    var onAudioLevels: (([Float]) -> Void)?

    // Private State
    private let frameProcessingQueue = DispatchQueue(
        label: "io.williampierce.Overview.VideoSampleBufferQueue"
    )
    private let audioProcessingQueue = DispatchQueue(
        label: "io.williampierce.Overview.AudioSampleBufferQueue"
    )
    private var continuation: AsyncThrowingStream<CapturedFrame, Error>.Continuation?
    private var streamOutput: CaptureEngineStreamOutput?
    private(set) var stream: SCStream?

    // MARK: - Stream Control

    func startCapture(configuration: SCStreamConfiguration, filter: SCContentFilter)
        -> AsyncThrowingStream<CapturedFrame, Error>
    {
        AsyncThrowingStream<CapturedFrame, Error> { continuation in
            logger.debug("Initializing capture stream with filter")
            self.continuation = continuation

            let streamOutput = CaptureEngineStreamOutput(continuation: continuation) {
                [weak self] levels in
                Task { @MainActor in self?.onAudioLevels?(levels) }
            }
            self.streamOutput = streamOutput

            do {
                self.stream = SCStream(
                    filter: filter,
                    configuration: configuration,
                    delegate: streamOutput
                )

                try self.stream?.addStreamOutput(
                    streamOutput,
                    type: .screen,
                    sampleHandlerQueue: self.frameProcessingQueue
                )
                // Added whether or not audio is captured, so that turning the audio
                // meter on needs only a new configuration. Without an output, the
                // stream would drop the audio and complain for every buffer.
                try self.stream?.addStreamOutput(
                    streamOutput,
                    type: .audio,
                    sampleHandlerQueue: self.audioProcessingQueue
                )

                // Without a handler, a failure to start is silently dropped and the
                // preview stays blank.
                self.stream?.startCapture { [logger] error in
                    if let error {
                        logger.logError(error, context: "Failed to start capture stream")
                        continuation.finish(throwing: error)
                    } else {
                        logger.info("Capture stream started successfully")
                    }
                }
            } catch {
                logger.logError(error, context: "Failed to initialize capture stream")
                continuation.finish(throwing: error)
            }
        }
    }

    func stopCapture() async {
        logger.debug("Initiating capture stream shutdown")

        // Let go of the stream before waiting on it, so that a stream started in
        // the meantime is not cleared afterwards.
        let stoppingStream = stream
        let stoppingContinuation = continuation
        let stoppingOutput = streamOutput
        stream = nil
        streamOutput = nil
        continuation = nil

        do {
            if let stoppingStream {
                try await stoppingStream.stopCapture()
                logger.info("Capture stream stopped successfully")
            }
            stoppingContinuation?.finish()
        } catch {
            logger.logError(error, context: "Failed to stop capture stream")
            stoppingContinuation?.finish(throwing: error)
        }

        // The stream holds its output weakly, so it must outlive the stop.
        withExtendedLifetime(stoppingOutput) {}
    }
}

// MARK: - Stream Output

/// Receives a stream's frames, audio and errors on their queues, and passes them on.
private final class CaptureEngineStreamOutput: NSObject, SCStreamOutput, SCStreamDelegate {
    // Dependencies
    private let continuation: AsyncThrowingStream<CapturedFrame, Error>.Continuation
    private let audioLevels: ([Float]) -> Void
    private let logger = AppLogger.capture

    // Private State
    /// Used only on the audio queue.
    private let spectrum = AudioSpectrum()

    init(
        continuation: AsyncThrowingStream<CapturedFrame, Error>.Continuation,
        audioLevels: @escaping ([Float]) -> Void
    ) {
        self.continuation = continuation
        self.audioLevels = audioLevels
        super.init()
        logger.debug("Initialized stream output handler")
    }

    // MARK: - Stream Output Handling

    func stream(
        _ stream: SCStream,
        didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of outputType: SCStreamOutputType
    ) {
        guard sampleBuffer.isValid else {
            logger.error("Received invalid sample buffer")
            return
        }

        switch outputType {
        case .screen:
            if let frame = createFrame(for: sampleBuffer) {
                continuation.yield(frame)
            }
        case .audio:
            // Silence is not passed on: the meter falls by itself, and a quiet
            // application would otherwise wake the main thread for nothing.
            if let levels = spectrum.levels(of: sampleBuffer), levels.contains(where: { $0 > 0 }) {
                audioLevels(levels)
            }
        default:
            break
        }
    }

    // MARK: - Frame Processing

    private func createFrame(for sampleBuffer: CMSampleBuffer) -> CapturedFrame? {
        guard
            let attachmentsArray = CMSampleBufferGetSampleAttachmentsArray(
                sampleBuffer,
                createIfNecessary: false
            ) as? [[SCStreamFrameInfo: Any]],
            let attachments = attachmentsArray.first
        else {
            logger.error("Failed to get sample buffer attachments")
            return nil
        }

        guard let statusRawValue = attachments[SCStreamFrameInfo.status] as? Int,
            let status = SCFrameStatus(rawValue: statusRawValue),
            status == .complete
        else {
            return nil
        }

        guard let pixelBuffer = sampleBuffer.imageBuffer else {
            logger.error("Missing image buffer in sample")
            return nil
        }

        guard let surfaceRef = CVPixelBufferGetIOSurface(pixelBuffer)?.takeUnretainedValue() else {
            logger.error("Failed to get IOSurface from buffer")
            return nil
        }

        let surface = unsafeBitCast(surfaceRef, to: IOSurface.self)

        guard let contentRectDict = attachments[.contentRect],
            let contentRect = CGRect(dictionaryRepresentation: contentRectDict as! CFDictionary),
            let contentScale = attachments[.contentScale] as? CGFloat,
            let scaleFactor = attachments[.scaleFactor] as? CGFloat
        else {
            logger.error("Failed to get frame metadata from attachments")
            return nil
        }

        return CapturedFrame(
            contentRect: contentRect,
            contentScale: contentScale,
            scaleFactor: scaleFactor,
            surface: surface
        )
    }

    // MARK: - Error Handling

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        logger.logError(error, context: "Stream stopped with error")
        continuation.finish(throwing: error)
    }
}

// MARK: - Support Types

struct CapturedFrame {
    let contentRect: CGRect
    let contentScale: CGFloat
    let scaleFactor: CGFloat
    let surface: IOSurface?

    var size: CGSize { contentRect.size }
}

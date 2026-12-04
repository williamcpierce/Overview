import AVFAudio
import AppKit
import CoreMedia
import XCTest

/// Issue #25: measuring the source's sound for the audio meter.
final class AudioSpectrumTests: XCTestCase {
    private let spectrum = AudioSpectrum()

    func testSilenceAndFullScaleAreTheEnds() {
        XCTAssertEqual(AudioSpectrum.level(ofAmplitude: 0), 0)
        XCTAssertEqual(AudioSpectrum.level(ofAmplitude: 1), 1)
        XCTAssertEqual(AudioSpectrum.level(ofAmplitude: 2), 1, "clipped audio is still full")
    }

    func testLevelsAreOnADecibelScale() {
        XCTAssertEqual(AudioSpectrum.level(ofAmplitude: 0.001), 0, accuracy: 0.001, "-60 dB")
        XCTAssertEqual(AudioSpectrum.level(ofAmplitude: 0.0001), 0, "below the floor")
        XCTAssertEqual(AudioSpectrum.level(ofAmplitude: 0.1), 2 / 3, accuracy: 0.001, "-20 dB")
    }

    func testNonsenseIsSilence() {
        XCTAssertEqual(AudioSpectrum.level(ofAmplitude: -1), 0)
        XCTAssertEqual(AudioSpectrum.level(ofAmplitude: .nan), 0)
        XCTAssertEqual(AudioSpectrum.level(ofAmplitude: .infinity), 0)
    }

    /// A tone moves its own bar: low, low-mid, high-mid and high.
    func testEachToneLightsItsOwnBand() {
        for (band, frequency) in [100, 700, 2_000, 5_500].enumerated() {
            let levels = levels(ofTone: Float(frequency), amplitude: 1)

            XCTAssertGreaterThan(levels[band], 0.9, "\(frequency) Hz in its band")
            for other in levels.indices where other != band {
                XCTAssertLessThan(levels[other], 0.4, "\(frequency) Hz in band \(other)")
            }
        }
    }

    func testAQuieterToneIsLower() {
        let loud = levels(ofTone: 700, amplitude: 1)[1]
        let quiet = levels(ofTone: 700, amplitude: 0.1)[1]

        XCTAssertEqual(loud - quiet, 1 / 3, accuracy: 0.05, "20 dB quieter")
    }

    /// The transform's working memory is kept between buffers, so one measured after
    /// another of a different length must not carry anything over.
    func testBuffersOfAnyLengthInTurnAreMeasuredAsOnTheirOwn() {
        for (frequency, count) in [(700, 1_024), (100, 300), (5_500, 1_024), (2_000, 64)] {
            let samples = tone(frequency: Float(frequency), amplitude: 1, count: count)
            let reused = samples.withUnsafeBufferPointer {
                spectrum.levels(of: $0, sampleRate: 16_000)
            }
            let fresh = samples.withUnsafeBufferPointer {
                AudioSpectrum().levels(of: $0, sampleRate: 16_000)
            }
            XCTAssertEqual(reused, fresh, "\(frequency) Hz in \(count) samples")
        }
    }

    func testSilenceAndShortBuffersAreSilent() {
        let silence = [Float](repeating: 0, count: 512)
        silence.withUnsafeBufferPointer {
            XCTAssertEqual(spectrum.levels(of: $0, sampleRate: 16_000), [0, 0, 0, 0])
        }
        let short = tone(frequency: 700, amplitude: 1, count: 32)
        short.withUnsafeBufferPointer {
            XCTAssertEqual(spectrum.levels(of: $0, sampleRate: 16_000), [0, 0, 0, 0])
        }
    }

    /// Buffers of any length are measured, not only powers of two.
    func testReadsTheBandsOfABufferFromAStream() throws {
        let format = try XCTUnwrap(
            AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1,
                interleaved: false))
        let buffer = try sampleBuffer(
            tone(frequency: 2_000, amplitude: 0.5, count: 900), format: format)

        let levels = try XCTUnwrap(spectrum.levels(of: buffer))

        XCTAssertEqual(levels.count, 4)
        XCTAssertGreaterThan(levels[2], 0.8)
        XCTAssertLessThan(levels[0], 0.4)
    }

    func testReadsTheFirstOfInterleavedChannels() throws {
        let format = try XCTUnwrap(
            AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 2,
                interleaved: true))
        let left = tone(frequency: 100, amplitude: 1, count: 512)
        let right = tone(frequency: 5_500, amplitude: 1, count: 512)
        let buffer = try sampleBuffer(zip(left, right).flatMap { [$0, $1] }, format: format)

        let levels = try XCTUnwrap(spectrum.levels(of: buffer))

        XCTAssertGreaterThan(levels[0], 0.9)
        XCTAssertLessThan(levels[3], 0.4)
    }

    func testIgnoresAudioInAnotherFormat() throws {
        let format = try XCTUnwrap(
            AVAudioFormat(
                commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1,
                interleaved: false))
        let buffer = try sampleBuffer([0, 0], format: format)

        XCTAssertNil(spectrum.levels(of: buffer))
    }

    func testAudioIsCapturedOnlyForTheMeter() {
        let size = CGSize(width: 100, height: 50)
        let off = CaptureConfigurationService.streamConfiguration(
            capturesAudio: false, frameRate: 10, size: size)
        let on = CaptureConfigurationService.streamConfiguration(
            capturesAudio: true, frameRate: 10, size: size)

        XCTAssertFalse(off.capturesAudio)
        XCTAssertTrue(on.capturesAudio)
        XCTAssertEqual(on.channelCount, 1)
        XCTAssertTrue(on.excludesCurrentProcessAudio)
        XCTAssertEqual(on.width, 100)
        XCTAssertEqual(on.height, 50)
        XCTAssertEqual(on.minimumFrameInterval.seconds, 0.1, accuracy: 0.001)
    }

    /// At 0 FPS, a stream kept for its sound asks for as little picture as it can.
    func testAListeningStreamAsksForAlmostNoPicture() {
        let listening = CaptureConfigurationService.streamConfiguration(
            capturesAudio: true, frameRate: CaptureCoordinator.listeningFrameRate,
            size: CaptureCoordinator.listeningSize)

        XCTAssertEqual(listening.minimumFrameInterval.seconds, 60, accuracy: 0.01)
        XCTAssertEqual(listening.width, 16)
        XCTAssertEqual(listening.height, 16)
        XCTAssertTrue(listening.capturesAudio)
    }

    // MARK: - Support

    private func tone(frequency: Float, amplitude: Float, count: Int) -> [Float] {
        (0..<count).map { amplitude * sin(2 * .pi * frequency * Float($0) / 16_000) }
    }

    private func levels(ofTone frequency: Float, amplitude: Float) -> [Float] {
        tone(frequency: frequency, amplitude: amplitude, count: 1_024).withUnsafeBufferPointer {
            spectrum.levels(of: $0, sampleRate: 16_000)
        }
    }

    /// A sample buffer like the ones a stream delivers, holding the given samples:
    /// the first channel's, or every channel's in turn when interleaved.
    private func sampleBuffer(_ samples: [Float], format: AVAudioFormat) throws
        -> CMSampleBuffer
    {
        let frames = samples.count / Int(format.isInterleaved ? format.channelCount : 1)
        let pcm = try XCTUnwrap(
            AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)))
        pcm.frameLength = AVAudioFrameCount(frames)
        if let channels = pcm.floatChannelData {
            for (index, sample) in samples.enumerated() { channels[0][index] = sample }
        }

        var description: CMAudioFormatDescription?
        XCTAssertEqual(
            CMAudioFormatDescriptionCreate(
                allocator: nil, asbd: format.streamDescription, layoutSize: 0, layout: nil,
                magicCookieSize: 0, magicCookie: nil, extensions: nil,
                formatDescriptionOut: &description),
            noErr)

        var buffer: CMSampleBuffer?
        XCTAssertEqual(
            CMAudioSampleBufferCreateWithPacketDescriptions(
                allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil,
                refcon: nil, formatDescription: try XCTUnwrap(description),
                sampleCount: frames, presentationTimeStamp: .zero,
                packetDescriptions: nil, sampleBufferOut: &buffer),
            noErr)
        let sampleBuffer = try XCTUnwrap(buffer)
        XCTAssertEqual(
            CMSampleBufferSetDataBufferFromAudioBufferList(
                sampleBuffer, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil,
                flags: 0, bufferList: pcm.audioBufferList),
            noErr)
        return sampleBuffer
    }
}

/// Issue #25: what the meter keeps showing after a sound, to say which client made it.
final class AudioMeterPeaksTests: OverviewTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    func testKeepsTheLoudestOfEachBand() {
        var peaks = AudioMeterPeaks()
        XCTAssertTrue(peaks.isEmpty)

        peaks.hear([0.2, 0.9, 0, 0], at: start, isSourceFocused: false, keeping: .untilSwitchedTo)
        peaks.hear(
            [0.5, 0.1, 0, 0.3], at: start + 1, isSourceFocused: false, keeping: .untilSwitchedTo)

        XCTAssertEqual(peaks.levels, [0.5, 0.9, 0, 0.3])
        XCTAssertEqual(peaks.lastHeard, start + 1)
    }

    func testSilenceKeepsNothing() {
        var peaks = AudioMeterPeaks()
        peaks.hear([0, 0, 0, 0], at: start, isSourceFocused: false, keeping: .untilSwitchedTo)

        XCTAssertTrue(peaks.isEmpty)
    }

    func testTheSourceInUseIsNotKept() {
        var peaks = AudioMeterPeaks()
        peaks.hear([1, 1, 1, 1], at: start, isSourceFocused: true, keeping: .untilSwitchedTo)

        XCTAssertTrue(peaks.isEmpty, "you are already looking at it")
    }

    func testClearingForgetsEverything() {
        var peaks = AudioMeterPeaks()
        peaks.hear([1, 1, 1, 1], at: start, isSourceFocused: false, keeping: .untilSwitchedTo)

        peaks.clear()

        XCTAssertEqual(peaks, AudioMeterPeaks())
    }

    func testExpiresAfterTheLatestSound() {
        var peaks = AudioMeterPeaks()
        XCTAssertNil(peaks.expiry(keeping: .tenSeconds), "nothing to expire")

        peaks.hear([1, 0, 0, 0], at: start, isSourceFocused: false, keeping: .untilSwitchedTo)
        peaks.hear(
            [0.5, 0, 0, 0], at: start + 4, isSourceFocused: false, keeping: .untilSwitchedTo)

        XCTAssertNil(peaks.expiry(keeping: .untilSwitchedTo))
        XCTAssertEqual(peaks.expiry(keeping: .tenSeconds), start + 14)
        XCTAssertEqual(peaks.expiry(keeping: .thirtySeconds), start + 34)
        XCTAssertEqual(peaks.expiry(keeping: .oneMinute), start + 64)
    }

    func testATimedHoldKeepsTheSourceInUse() {
        var peaks = AudioMeterPeaks()
        peaks.hear([1, 0, 0, 0], at: start, isSourceFocused: true, keeping: .tenSeconds)

        XCTAssertEqual(peaks.levels, [1, 0, 0, 0], "only the time clears a timed hold")
    }

    @MainActor
    private func meterInAWindow() -> (AudioMeterView, NSWindow) {
        let size = AudioMeterView.size(scale: 1)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let meter = AudioMeterView(frame: NSRect(origin: .zero, size: size))
        window.contentView = meter
        return (meter, window)
    }

    @MainActor
    func testSwitchingToTheSourceClearsTheMeter() {
        let (meter, window) = meterInAWindow()
        defer { window.close() }
        meter.show([0.4, 1, 0.2, 0])
        XCTAssertEqual(meter.peaks.levels, [0.4, 1, 0.2, 0])

        meter.isSourceFocused = true
        XCTAssertTrue(meter.peaks.isEmpty)

        meter.show([1, 1, 1, 1])
        XCTAssertTrue(meter.peaks.isEmpty, "not kept while in use")

        meter.isSourceFocused = false
        meter.show([0, 0.3, 0, 0])
        XCTAssertEqual(meter.peaks.levels, [0, 0.3, 0, 0])
    }

    /// The peaks fade with their plate, rather than vanishing as it begins to fade.
    @MainActor
    func testClearedPeaksFadeAwayWithThePlate() async throws {
        let (meter, window) = meterInAWindow()
        defer { window.close() }
        window.orderFrontRegardless()
        meter.layoutSubtreeIfNeeded()
        meter.show([0.5, 1, 0.25, 0])

        meter.isSourceFocused = true

        XCTAssertTrue(meter.peaks.isEmpty)
        XCTAssertEqual(meter.shownPeakLevels, [0.5, 1, 0.25, 0], "still drawn while fading")
        try await waitUntil("the faded peaks are put away", timeout: 3) {
            meter.shownPeakLevels == [0, 0, 0, 0]
        }
    }

    @MainActor
    func testATimedHoldIsNotClearedBySwitchingToTheSource() {
        let (meter, window) = meterInAWindow()
        defer { window.close() }
        meter.hold = .thirtySeconds
        meter.show([0.4, 1, 0.2, 0])

        meter.isSourceFocused = true
        XCTAssertEqual(meter.peaks.levels, [0.4, 1, 0.2, 0], "kept for its time")

        meter.show([1, 0, 0, 0])
        XCTAssertEqual(meter.peaks.levels, [1, 1, 0.2, 0], "the source in use is kept too")

        meter.hold = .untilSwitchedTo
        XCTAssertTrue(meter.peaks.isEmpty, "now cleared, as it is in use")
    }

    @MainActor
    func testTheBackgroundOpacityDarkensThePlate() {
        let meter = AudioMeterView()
        XCTAssertEqual(meter.plateColor?.alpha ?? 0, 0.35, accuracy: 0.001)

        meter.backgroundOpacity = 0.8
        XCTAssertEqual(meter.plateColor?.alpha ?? 0, 0.8, accuracy: 0.001)

        meter.backgroundOpacity = 0
        XCTAssertEqual(meter.plateColor?.alpha ?? 1, 0, accuracy: 0.001, "only the bars")
    }

    @MainActor
    func testTheMeterHasSquareCorners() throws {
        let meter = AudioMeterView(
            frame: CGRect(origin: .zero, size: AudioMeterView.size(scale: 2)))
        meter.scale = 2
        meter.layout()

        func layers(in layer: CALayer) -> [CALayer] {
            [layer] + (layer.sublayers ?? []).flatMap(layers)
        }
        let all = layers(in: try XCTUnwrap(meter.layer))
        XCTAssertGreaterThan(all.count, 8, "the plate and every bar")
        XCTAssertEqual(all.map(\.cornerRadius).max(), 0)
    }

    func testSizesScaleTheWholeMeter() {
        let small = AudioMeterView.size(scale: AudioMeterSize.small.scale)
        let large = AudioMeterView.size(scale: AudioMeterSize.large.scale)

        XCTAssertEqual(small, CGSize(width: 26, height: 20))
        XCTAssertEqual(large, CGSize(width: 52, height: 40))
        XCTAssertEqual(AudioMeterSize.medium.scale, 1.5)
    }

}

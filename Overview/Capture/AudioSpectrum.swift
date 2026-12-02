/*
 Capture/AudioSpectrum.swift
 Overview

 How loud a stream's audio is in four bands of frequency, from low to high, each
 from 0 for silence to 1 for full scale.
*/

import Accelerate
import CoreMedia

/// Measures audio buffers. Holds a transform's working memory, so each stream
/// keeps its own and uses it from one queue at a time.
final class AudioSpectrum {
    /// Where each band starts and ends, in hertz. Wider toward the top, as hearing
    /// is, so that a voice, an engine and an alarm each move a different bar.
    static let bandEdges: [Float] = [20, 300, 1_200, 3_500, 20_000]
    static var bandCount: Int { bandEdges.count - 1 }

    /// The quietest sound drawn, in decibels below full scale. Anything quieter
    /// counts as silence.
    static let floorDecibels: Float = -60

    /// The most samples measured from each buffer, as a power of two.
    private static let maximumLog2Length: vDSP_Length = 10
    /// Fewer samples than this cannot tell the lowest band apart.
    private static let minimumLog2Length: vDSP_Length = 6

    // Private State
    private let setup: FFTSetup
    private var windows: [Int: [Float]] = [:]
    /// Working memory for the transform, kept from one buffer to the next, since a
    /// stream delivers buffers of one length all the time.
    private var windowed: [Float] = []
    private var real: [Float] = []
    private var imaginary: [Float] = []
    private var magnitudes: [Float] = []

    init() {
        guard
            let setup = vDSP_create_fftsetup(Self.maximumLog2Length, FFTRadix(kFFTRadix2))
        else { preconditionFailure("vDSP could not prepare a transform") }
        self.setup = setup
    }

    deinit {
        vDSP_destroy_fftsetup(setup)
    }

    // MARK: - Levels

    /// The level to draw for a sine wave's amplitude, on a decibel scale, so that a
    /// quiet alert is still visible beside a loud one.
    static func level(ofAmplitude amplitude: Float) -> Float {
        guard amplitude.isFinite, amplitude > 0 else { return 0 }
        let decibels = 20 * log10(amplitude)
        return min(1, max(0, (decibels - floorDecibels) / -floorDecibels))
    }

    /// Each band's level in a buffer of 32-bit float audio, the format
    /// ScreenCaptureKit delivers, or nil for any other format. Only the first
    /// channel is measured: streams are configured with one.
    func levels(of sampleBuffer: CMSampleBuffer) -> [Float]? {
        guard let format = sampleBuffer.formatDescription?.audioStreamBasicDescription,
            format.mFormatID == kAudioFormatLinearPCM,
            format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
            format.mBitsPerChannel == 32
        else { return nil }

        // Interleaved channels alternate within one buffer.
        let isInterleaved = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
        let stride = isInterleaved ? Int(max(1, format.mChannelsPerFrame)) : 1

        return try? sampleBuffer.withAudioBufferList { buffers, _ in
            guard let buffer = buffers.first, let data = buffer.mData else {
                return [Float](repeating: 0, count: Self.bandCount)
            }
            let all = UnsafeBufferPointer(
                start: data.assumingMemoryBound(to: Float.self),
                count: Int(buffer.mDataByteSize) / MemoryLayout<Float>.size)
            if stride == 1 {
                return levels(of: all, sampleRate: Float(format.mSampleRate))
            }
            let first = Swift.stride(from: 0, to: all.count, by: stride).map { all[$0] }
            return first.withUnsafeBufferPointer {
                levels(of: $0, sampleRate: Float(format.mSampleRate))
            }
        }
    }

    /// Each band's level: the loudest frequency within it, measured over the
    /// latest samples, as many as a power of two allows.
    func levels(of samples: UnsafeBufferPointer<Float>, sampleRate: Float) -> [Float] {
        guard sampleRate > 0, samples.count >= 1 << Self.minimumLog2Length else {
            return [Float](repeating: 0, count: Self.bandCount)
        }

        let log2Length = min(
            Self.maximumLog2Length,
            vDSP_Length(Int.bitWidth - 1 - samples.count.leadingZeroBitCount))
        let length = 1 << Int(log2Length)
        let window = window(length: length)

        if windowed.count != length {
            windowed = [Float](repeating: 0, count: length)
            // The transform's output, packed: the real and imaginary parts of each
            // frequency below the highest.
            real = [Float](repeating: 0, count: length / 2)
            imaginary = [Float](repeating: 0, count: length / 2)
            magnitudes = [Float](repeating: 0, count: length / 2)
        }
        vDSP.multiply(
            UnsafeBufferPointer(rebasing: samples[(samples.count - length)...]), window,
            result: &windowed)

        real.withUnsafeMutableBufferPointer { realPart in
            imaginary.withUnsafeMutableBufferPointer { imaginaryPart in
                var split = DSPSplitComplex(
                    realp: realPart.baseAddress!, imagp: imaginaryPart.baseAddress!)
                windowed.withUnsafeBytes {
                    vDSP_ctoz(
                        $0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1,
                        vDSP_Length(length / 2))
                }
                vDSP_fft_zrip(setup, &split, 1, log2Length, FFTDirection(FFT_FORWARD))
                // The first pair holds the constant and the highest frequency, which
                // fall outside every band.
                split.realp[0] = 0
                split.imagp[0] = 0
                vDSP.absolute(split, result: &magnitudes)
            }
        }

        // A full-scale sine wave, through a Hann window and this transform, peaks at
        // a quarter of the length times two.
        let fullScale = Float(length) / 2
        let binWidth = sampleRate / Float(length)
        return (0..<Self.bandCount).map { band in
            let low = max(1, Int((Self.bandEdges[band] / binWidth).rounded(.up)))
            let high = min(magnitudes.count - 1, Int(Self.bandEdges[band + 1] / binWidth))
            guard low <= high else { return 0 }
            let loudest = magnitudes[low...high].max() ?? 0
            return Self.level(ofAmplitude: loudest / fullScale)
        }
    }

    private func window(length: Int) -> [Float] {
        if let window = windows[length] { return window }
        let window = vDSP.window(
            ofType: Float.self, usingSequence: .hanningDenormalized, count: length,
            isHalfWindow: false)
        windows[length] = window
        return window
    }
}

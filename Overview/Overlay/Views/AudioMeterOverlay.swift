/*
 Overlay/Views/AudioMeterOverlay.swift
 Overview

 Four small bars in a corner of the preview, away from the title, that rise with
 the sound its source's application plays, low frequencies on the left. Fainter
 bars keep the loudest each has been after the sound ends, so that the preview
 still says which client made it. Levels go straight to layers, as frames do, so
 that the preview is not redrawn for each one.
*/

import Combine
import Defaults
import SwiftUI

struct AudioMeterOverlay: View {
    // Dependencies
    let captureCoordinator: CaptureCoordinator
    let isSourceFocused: Bool

    // Overlay Settings
    @Default(.audioMeterEnabled) private var audioMeterEnabled
    @Default(.audioMeterColor) private var audioMeterColor
    @Default(.audioMeterHold) private var audioMeterHold
    @Default(.audioMeterSize) private var audioMeterSize
    @Default(.audioMeterBackgroundOpacity) private var audioMeterBackgroundOpacity
    @Default(.sourceTitleAtTop) private var isTitleAtTop

    var body: some View {
        if audioMeterEnabled {
            let size = AudioMeterView.size(scale: audioMeterSize.scale)
            AudioMeter(
                levels: captureCoordinator.audioLevels, color: NSColor(audioMeterColor),
                hold: audioMeterHold, scale: audioMeterSize.scale,
                backgroundOpacity: audioMeterBackgroundOpacity, isSourceFocused: isSourceFocused
            )
            .frame(width: size.width, height: size.height)
            .padding(6)
            .frame(
                maxWidth: .infinity, maxHeight: .infinity,
                alignment: isTitleAtTop ? .bottomLeading : .topLeading
            )
            .allowsHitTesting(false)
        }
    }
}

private struct AudioMeter: NSViewRepresentable {
    let levels: PassthroughSubject<[Float], Never>
    let color: NSColor
    let hold: AudioMeterHold
    let scale: CGFloat
    let backgroundOpacity: Double
    let isSourceFocused: Bool

    func makeNSView(context: Context) -> AudioMeterView {
        let view = AudioMeterView()
        view.subscribe(to: levels)
        return view
    }

    func updateNSView(_ nsView: AudioMeterView, context: Context) {
        nsView.color = color
        nsView.hold = hold
        nsView.scale = scale
        nsView.backgroundOpacity = backgroundOpacity
        nsView.isSourceFocused = isSourceFocused
    }

    static func dismantleNSView(_ nsView: AudioMeterView, coordinator: ()) {
        nsView.unsubscribe()
    }
}

/// Draws the latest levels as bars that rise at once and fall away by themselves,
/// since a silent application sends no levels at all, over fainter bars at the
/// peaks kept since the meter was cleared. The plate behind them, which keeps them
/// readable over any window, stays while there are peaks and otherwise fades with
/// the bars. When the peaks are cleared, the plate fades with every bar on it.
final class AudioMeterView: NSView {
    /// How long a level is held before it falls, so that a short sound is seen.
    static let holdDuration: CFTimeInterval = 0.3
    /// How long a bar takes to fall from full height.
    static let fallDuration: CFTimeInterval = 0.8
    /// How strongly the kept peaks are drawn, compared with the live bars.
    static let peakOpacity: Float = 0.5

    // Dimensions at the small size, in points, scaled for the others.
    static let barWidth: CGFloat = 3
    static let barSpacing: CGFloat = 2
    static let barHeight: CGFloat = 14
    static let inset: CGFloat = 3

    static func size(scale: CGFloat) -> CGSize {
        let count = CGFloat(AudioSpectrum.bandCount)
        return CGSize(
            width: (count * barWidth + (count - 1) * barSpacing + 2 * inset + 2) * scale,
            height: (barHeight + 2 * inset) * scale)
    }

    // Private State
    private let plate = CALayer()
    private let bars: [CALayer] = (0..<AudioSpectrum.bandCount).map { _ in CALayer() }
    private let peakBars: [CALayer] = (0..<AudioSpectrum.bandCount).map { _ in CALayer() }
    private var subscription: AnyCancellable?
    private(set) var peaks = AudioMeterPeaks()
    private var expiryTimer: Timer?

    // Public State
    var color: NSColor = .systemGreen {
        didSet { (bars + peakBars).forEach { $0.backgroundColor = color.cgColor } }
    }

    var hold: AudioMeterHold = .untilSwitchedTo {
        didSet {
            guard hold != oldValue else { return }
            scheduleExpiry()
            clearIfSwitchedTo()
        }
    }

    var scale: CGFloat = 1 {
        didSet {
            if scale != oldValue { needsLayout = true }
        }
    }

    /// How dark the plate behind the bars is, from 0 to 1.
    var backgroundOpacity: Double = 0.35 {
        didSet {
            if backgroundOpacity != oldValue { updatePlateColor() }
        }
    }

    /// The plate's color, whose alpha is the background opacity.
    var plateColor: CGColor? { plate.backgroundColor }

    var isSourceFocused = false {
        didSet {
            if isSourceFocused != oldValue { clearIfSwitchedTo() }
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        updatePlateColor()
        plate.cornerRadius = 4
        plate.opacity = 0
        layer?.addSublayer(plate)

        // Peaks first, so the live bars are drawn over them.
        for bar in peakBars + bars {
            bar.anchorPoint = .zero
            bar.cornerRadius = 1
            bar.backgroundColor = color.cgColor
            // At rest a bar has no height.
            bar.transform = CATransform3DMakeScale(1, 0, 1)
            plate.addSublayer(bar)
        }
        peakBars.forEach { $0.opacity = Self.peakOpacity }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        withoutAnimation {
            plate.frame = bounds
            plate.cornerRadius = 4 * scale
            for (index, pair) in zip(bars, peakBars).enumerated() {
                for bar in [pair.0, pair.1] {
                    bar.bounds = CGRect(
                        x: 0, y: 0, width: Self.barWidth * scale, height: Self.barHeight * scale)
                    bar.cornerRadius = scale
                    bar.position = CGPoint(
                        x: (Self.inset + 1 + CGFloat(index) * (Self.barWidth + Self.barSpacing))
                            * scale,
                        y: Self.inset * scale)
                }
            }
        }
    }

    private func updatePlateColor() {
        withoutAnimation {
            plate.backgroundColor =
                NSColor.black.withAlphaComponent(min(1, max(0, backgroundOpacity))).cgColor
        }
    }

    func subscribe(to levels: some Publisher<[Float], Never>) {
        subscription = levels.sink { [weak self] levels in self?.show(levels) }
    }

    func unsubscribe() {
        subscription = nil
        expiryTimer?.invalidate()
        expiryTimer = nil
    }

    /// Each live bar's height on screen now, from 0 to 1.
    var shownLevels: [CGFloat] {
        bars.map { bar in
            (bar.presentation() ?? bar).value(forKeyPath: "transform.scale.y") as? CGFloat ?? 0
        }
    }

    // MARK: - Showing Sound

    func show(_ levels: [Float]) {
        let start = CACurrentMediaTime() + Self.holdDuration
        var rose = false

        for (bar, (level, shown)) in zip(bars, zip(levels, shownLevels)) {
            let level = CGFloat(min(1, max(0, level)))
            // A quieter sound than the one still shown leaves it to fall.
            guard level > 0, level >= shown else { continue }
            bar.add(fall(keyPath: "transform.scale.y", from: level, start: start), forKey: "level")
            rose = true
        }

        peaks.hear(levels, at: Date(), isSourceFocused: isSourceFocused, keeping: hold)
        if !peaks.isEmpty {
            showPeaks()
            // A timer already set finds the later expiry when it fires.
            if expiryTimer == nil { scheduleExpiry() }
        } else if rose {
            plate.add(fall(keyPath: "opacity", from: 1, start: start), forKey: "level")
        }
    }

    private func showPeaks() {
        withoutAnimation {
            plate.removeAnimation(forKey: "level")
            plate.opacity = 1
            for (bar, level) in zip(peakBars, peaks.levels) {
                bar.transform = CATransform3DMakeScale(1, CGFloat(level), 1)
            }
        }
    }

    /// Switching to the source clears what was kept, when the hold says so: its
    /// sound has been seen to. A timed hold runs its course whatever is in use.
    private func clearIfSwitchedTo() {
        if isSourceFocused, hold.clearsOnSwitch, !peaks.isEmpty { clearPeaks() }
    }

    /// Fades the plate, and the bars on it, away together. The peaks keep their
    /// height until the fade is over, so they fade rather than vanish.
    private func clearPeaks() {
        peaks.clear()
        expiryTimer?.invalidate()
        expiryTimer = nil

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = (plate.presentation() ?? plate).opacity
        fade.toValue = 0
        fade.duration = Self.fallDuration
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in
            // A sound heard during the fade has peaks of its own to show.
            guard let self, self.peaks.isEmpty else { return }
            self.withoutAnimation {
                self.peakBars.forEach { $0.transform = CATransform3DMakeScale(1, 0, 1) }
            }
        }
        plate.opacity = 0
        plate.add(fade, forKey: "level")
        CATransaction.commit()
    }

    /// Each kept peak's height as drawn, from 0 to 1. They keep their height while
    /// the plate fades.
    var shownPeakLevels: [CGFloat] {
        peakBars.map { $0.value(forKeyPath: "transform.scale.y") as? CGFloat ?? 0 }
    }

    private func scheduleExpiry() {
        expiryTimer?.invalidate()
        expiryTimer = nil
        guard let expiry = peaks.expiry(keeping: hold) else { return }

        let timer = Timer(fire: expiry, interval: 0, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.expiryTimer = nil
            guard let expiry = self.peaks.expiry(keeping: self.hold) else { return }
            // A later sound moved the expiry on.
            if expiry > Date() {
                self.scheduleExpiry()
            } else {
                self.clearPeaks()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        expiryTimer = timer
    }

    // MARK: - Animation

    /// Shows a value for the hold, then lets it fall to nothing, which is where the
    /// layer rests.
    private func fall(keyPath: String, from value: CGFloat, start: CFTimeInterval)
        -> CABasicAnimation
    {
        let fall = CABasicAnimation(keyPath: keyPath)
        fall.fromValue = value
        fall.toValue = 0
        fall.beginTime = start
        fall.duration = Self.fallDuration * Double(value)
        // Shows the value during the hold, before the fall begins.
        fall.fillMode = .backwards
        return fall
    }

    private func withoutAnimation(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }
}

/*
 Overlay/AudioMeterPeaks.swift
 Overview

 What the audio meter keeps showing after a sound ends, so that the preview
 still says which client made it.
*/

import Foundation

/// The loudest level of each band since the meter was last cleared.
struct AudioMeterPeaks: Equatable {
    private(set) var levels = [Float](repeating: 0, count: AudioSpectrum.bandCount)
    /// When the latest sound was heard, or nil while there is nothing to show.
    private(set) var lastHeard: Date?

    var isEmpty: Bool { lastHeard == nil }

    /// Keeps the louder of each band. While switching to the source clears the
    /// meter, the sound of the source in use is not kept: you are already looking
    /// at it. A timed hold keeps every sound.
    mutating func hear(
        _ newLevels: [Float], at time: Date, isSourceFocused: Bool, keeping hold: AudioMeterHold
    ) {
        guard !(isSourceFocused && hold.clearsOnSwitch), newLevels.contains(where: { $0 > 0 })
        else { return }
        levels = zip(levels, newLevels).map { max($0, min(1, max(0, $1))) }
        lastHeard = time
    }

    mutating func clear() {
        self = AudioMeterPeaks()
    }

    /// When the peaks should be cleared, counted from the latest sound so that a
    /// repeated alert keeps them, or nil if only switching to the source clears them.
    func expiry(keeping hold: AudioMeterHold) -> Date? {
        guard let lastHeard, let duration = hold.duration else { return nil }
        return lastHeard.addingTimeInterval(duration)
    }
}

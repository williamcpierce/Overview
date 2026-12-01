/*
 Shortcut/PreviewCycle.swift
 Overview

 Chooses which previewed application to focus when cycling through previews.
*/

import Foundation

struct CycleTarget {
    let processID: pid_t
    let focus: () -> Void
}

enum PreviewCycle {
    /// Returns the target after, or before, the focused application.
    ///
    /// Focus can only be tracked per application process, so several previews of
    /// one process count as a single stop, taken in the order first seen.
    static func nextTarget(
        in targets: [CycleTarget],
        focusedProcessID: pid_t?,
        forward: Bool
    ) -> CycleTarget? {
        var seen = Set<pid_t>()
        let stops = targets.filter { seen.insert($0.processID).inserted }
        guard !stops.isEmpty else { return nil }

        guard let current = stops.firstIndex(where: { $0.processID == focusedProcessID }) else {
            return forward ? stops.first : stops.last
        }

        let step = forward ? 1 : stops.count - 1
        return stops[(current + step) % stops.count]
    }
}

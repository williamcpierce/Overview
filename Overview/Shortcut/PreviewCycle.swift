/*
 Shortcut/PreviewCycle.swift
 Overview

 Chooses which previewed window to focus when cycling through previews.
*/

import CoreGraphics

struct CycleTarget {
    let processID: pid_t
    var windowID: CGWindowID? = nil
    let focus: () -> Void
}

enum PreviewCycle {
    /// Returns the target after, or before, the focused window.
    ///
    /// Where the window in use is known, each previewed window is a stop. Where
    /// only the application is, several previews of one process count as a
    /// single stop, since there is no telling which of them is in use. Stops are
    /// taken in the order first seen.
    static func nextTarget(
        in targets: [CycleTarget],
        focusedProcessID: pid_t?,
        focusedWindowID: CGWindowID? = nil,
        forward: Bool
    ) -> CycleTarget? {
        struct Stop: Hashable {
            let processID: pid_t
            let windowID: CGWindowID?
        }
        let byWindow = focusedWindowID != nil
        var seen = Set<Stop>()
        let stops = targets.filter {
            seen.insert(Stop(processID: $0.processID, windowID: byWindow ? $0.windowID : nil))
                .inserted
        }
        guard !stops.isEmpty else { return nil }

        let current =
            stops.firstIndex {
                byWindow && $0.processID == focusedProcessID && $0.windowID == focusedWindowID
            } ?? stops.firstIndex { $0.processID == focusedProcessID }
        guard let current else {
            return forward ? stops.first : stops.last
        }

        let step = forward ? 1 : stops.count - 1
        return stops[(current + step) % stops.count]
    }
}

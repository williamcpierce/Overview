/*
 Source/PointerNudge.swift
 Overview

 Moves the pointer by one point and back after a shortcut switches windows, so
 that the window now in front learns where the pointer is (#408). Some games
 otherwise take a click where the pointer was when they were last in front, or
 at the top left, until the pointer moves.
*/

import CoreGraphics
import Defaults

enum PointerNudge {
    /// Long enough for the window to come to the front first.
    static let delay: UInt64 = 80_000_000

    /// When the setting is on and Accessibility permission allows posting events.
    @MainActor
    static func afterSwitching() {
        guard Defaults[.nudgesPointerAfterSwitching], AccessibilityPermission.isGranted else {
            return
        }

        Task {
            try? await Task.sleep(nanoseconds: delay)
            guard let location = CGEvent(source: nil)?.location else { return }
            for point in path(from: location) {
                CGEvent(
                    mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point,
                    mouseButton: .left)?
                    .post(tap: .cghidEventTap)
            }
        }
    }

    /// One point across and back, ending where the pointer was.
    static func path(from location: CGPoint) -> [CGPoint] {
        [CGPoint(x: location.x + 1, y: location.y), location]
    }
}

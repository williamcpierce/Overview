/*
 Window/Window.swift
 Overview

 Created by William Pierce on 1/5/25.
*/

import Foundation

struct Window: Codable, Equatable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    /// The window the preview showed. Absent in data saved before v1.3.0.
    var source: SavedSource?

    var frame: NSRect {
        NSRect(x: x, y: y, width: width, height: height)
    }

    init(frame: NSRect, source: SavedSource? = nil) {
        self.x = frame.origin.x
        self.y = frame.origin.y
        self.width = frame.width
        self.height = frame.height
        self.source = source
    }
}

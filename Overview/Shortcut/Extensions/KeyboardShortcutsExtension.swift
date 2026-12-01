/*
 Shortcut/Extensions/KeyboardShortcutsExtension.swift
 Overview

 The names of Overview's fixed global shortcuts, and how a name is saved with a
 window shortcut. Window shortcuts get a name each when created.
*/

import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let toggleHideAllPreviews = Self("toggleHideAllPreviews")
    static let cyclePreviewsForward = Self("cyclePreviewsForward")
    static let cyclePreviewsBackward = Self("cyclePreviewsBackward")
    static let holdToEditPreviews = Self("holdToEditPreviews")
}

extension KeyboardShortcuts.Name: @retroactive Codable {
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(self.rawValue)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue: String = try container.decode(String.self)
        self.init(rawValue)
    }
}

/*
 Shortcut/Shortcut.swift
 Overview

 Created by William Pierce on 2/16/25.
*/

import Foundation
import KeyboardShortcuts

struct Shortcut: Identifiable, Codable, Hashable {
    let id: UUID
    var windowTitles: [String]
    let shortcutName: KeyboardShortcuts.Name
    var isEnabled: Bool = true

    init(
        windowTitles: [String], shortcutName: KeyboardShortcuts.Name,
        isEnabled: Bool = true
    ) {
        self.id = UUID()
        self.windowTitles = windowTitles
        self.shortcutName = shortcutName
        self.isEnabled = isEnabled
    }

    /// Shortcuts saved before v1.2.2 have no `isEnabled`, and would otherwise all
    /// fail to load.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        windowTitles = try values.decode([String].self, forKey: .windowTitles)
        shortcutName = try values.decode(KeyboardShortcuts.Name.self, forKey: .shortcutName)
        isEnabled = try values.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(windowTitles)
        hasher.combine(shortcutName)
        hasher.combine(isEnabled)
    }
}

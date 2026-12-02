/*
 Layout/Layout.swift
 Overview
*/

import Foundation

/// A layout as shown in, and read from, the JSON editor.
struct LayoutJSON: Codable {
    var name: String
    var windows: [SavedWindow]
    var opensWithWindows: Bool

    init(name: String, windows: [SavedWindow], opensWithWindows: Bool = false) {
        self.name = name
        self.windows = windows
        self.opensWithWindows = opensWithWindows
    }

    /// Text written before layouts could open with their windows has no
    /// `opensWithWindows`.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.decode(String.self, forKey: .name)
        windows = try values.decode([SavedWindow].self, forKey: .windows)
        opensWithWindows =
            try values.decodeIfPresent(Bool.self, forKey: .opensWithWindows) ?? false
    }
}

struct Layout: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var windows: [SavedWindow]
    /// Whether each preview opens by itself, where the layout has it, whenever its
    /// window appears.
    var opensWithWindows: Bool
    var createdAt: Date
    var updatedAt: Date

    init(name: String, windows: [SavedWindow], opensWithWindows: Bool = false) {
        self.id = UUID()
        self.name = name
        self.windows = windows
        self.opensWithWindows = opensWithWindows
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    /// Layouts saved before they could open with their windows have no
    /// `opensWithWindows`, and would otherwise all fail to load.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        windows = try values.decode([SavedWindow].self, forKey: .windows)
        opensWithWindows =
            try values.decodeIfPresent(Bool.self, forKey: .opensWithWindows) ?? false
        createdAt = try values.decode(Date.self, forKey: .createdAt)
        updatedAt = try values.decode(Date.self, forKey: .updatedAt)
    }

    mutating func update(
        name: String? = nil, windows: [SavedWindow]? = nil, opensWithWindows: Bool? = nil
    ) {
        if let name = name {
            self.name = name
        }

        if let windows = windows {
            self.windows = windows
        }

        if let opensWithWindows {
            self.opensWithWindows = opensWithWindows
        }

        self.updatedAt = Date()
    }
}

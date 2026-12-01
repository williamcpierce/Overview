/*
 Layout/Layout.swift
 Overview
*/

import Foundation

/// A layout as shown in, and read from, the JSON editor.
struct LayoutJSON: Codable {
    var name: String
    var windows: [SavedWindow]
}

struct Layout: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var windows: [SavedWindow]
    var createdAt: Date
    var updatedAt: Date

    init(name: String, windows: [SavedWindow]) {
        self.id = UUID()
        self.name = name
        self.windows = windows
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    mutating func update(name: String? = nil, windows: [SavedWindow]? = nil) {
        if let name = name {
            self.name = name
        }

        if let windows = windows {
            self.windows = windows
        }

        self.updatedAt = Date()
    }
}

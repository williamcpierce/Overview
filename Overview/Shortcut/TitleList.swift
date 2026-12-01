/*
 Shortcut/TitleList.swift
 Overview

 The window titles of one shortcut while they are being edited.
*/

import Foundation

struct TitleList {
    struct Entry: Identifiable {
        let id = UUID()
        var title: String
    }

    var entries: [Entry]

    init(_ titles: [String]) {
        entries = titles.map { Entry(title: $0) }
    }

    /// The titles as they would be saved: trimmed, without empty rows.
    var titles: [String] {
        entries.map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var canSave: Bool { !titles.isEmpty }

    mutating func add(_ title: String = "") {
        entries.append(Entry(title: title))
    }

    mutating func remove(_ id: Entry.ID) {
        entries.removeAll { $0.id == id }
    }

    /// Moves a title earlier (-1) or later (1). Does nothing past either end.
    mutating func move(_ id: Entry.ID, by offset: Int) {
        guard let index = entries.firstIndex(where: { $0.id == id }),
            entries.indices.contains(index + offset)
        else { return }

        entries.swapAt(index, index + offset)
    }
}

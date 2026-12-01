/*
 Shortcut/ShortcutJSON.swift
 Overview

 Every window shortcut as the text shown by the JSON editor. The keys are not
 in the text: they belong to the shortcut with that id, which keeps them.
*/

import Foundation

struct ShortcutJSON: Codable, Equatable {
    /// Left out for a new shortcut, whose keys are then set in the list.
    var id: UUID?
    var windowTitles: [String]
    var isEnabled: Bool

    init(id: UUID? = nil, windowTitles: [String], isEnabled: Bool = true) {
        self.id = id
        self.windowTitles = windowTitles
        self.isEnabled = isEnabled
    }

    /// Only the titles are needed, so that a new shortcut is quick to type.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id)
        windowTitles = try values.decode([String].self, forKey: .windowTitles)
        isEnabled = try values.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
    }

    enum Problem: LocalizedError, Equatable {
        case notJSON(String)
        /// Shortcuts are counted from 1, as a person would.
        case noTitles(shortcut: Int)
        case blankTitle(shortcut: Int)
        case repeatedID

        var errorDescription: String? {
            switch self {
            case .notJSON(let reason): return "JSON Error: \(reason)"
            case .noTitles(let number): return "Shortcut \(number) has no window titles"
            case .blankTitle(let number): return "Shortcut \(number) has an empty window title"
            case .repeatedID: return "Two shortcuts have the same id"
            }
        }
    }

    static func text(for shortcuts: [Shortcut]) -> String {
        let entries = shortcuts.map {
            ShortcutJSON(id: $0.id, windowTitles: $0.windowTitles, isEnabled: $0.isEnabled)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = (try? encoder.encode(entries)) ?? Data("[]".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    static func entries(fromText text: String) throws -> [ShortcutJSON] {
        let entries: [ShortcutJSON]
        do {
            entries = try JSONDecoder().decode(
                [ShortcutJSON].self, from: Data(text.withStraightQuotes.utf8))
        } catch {
            throw Problem.notJSON(error.localizedDescription)
        }

        for (index, entry) in entries.enumerated() {
            if entry.windowTitles.isEmpty { throw Problem.noTitles(shortcut: index + 1) }
            if entry.windowTitles.contains("") { throw Problem.blankTitle(shortcut: index + 1) }
        }
        let ids = entries.compactMap(\.id)
        guard Set(ids).count == ids.count else { throw Problem.repeatedID }
        return entries
    }
}

/*
 Shortcut/ShortcutTitles.swift
 Overview

 Reads and writes the window titles of a shortcut as typed by the user.
*/

import Foundation

enum ShortcutTitles {
    enum Problem: LocalizedError, Equatable {
        case empty
        case blankTitle
        case notJSON(String)

        var errorDescription: String? {
            switch self {
            case .empty: return "Window titles list cannot be empty"
            case .blankTitle: return "Window titles cannot be empty strings"
            case .notJSON(let reason): return "JSON Error: \(reason)"
            }
        }
    }

    /// Titles typed into one field, separated by commas.
    static func list(fromCommaSeparated text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func json(for titles: [String]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = (try? encoder.encode(titles)) ?? Data("[]".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    static func list(fromJSON text: String) throws -> [String] {
        let titles: [String]
        do {
            titles = try JSONDecoder().decode(
                [String].self, from: Data(text.withStraightQuotes.utf8))
        } catch {
            throw Problem.notJSON(error.localizedDescription)
        }

        guard !titles.isEmpty else { throw Problem.empty }
        guard !titles.contains("") else { throw Problem.blankTitle }
        return titles
    }
}

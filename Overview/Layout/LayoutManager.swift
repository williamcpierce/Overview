/*
 Layout/LayoutManager.swift
 Overview

 The saved layouts: creating, updating, deleting and importing them, and which
 one applies on launch. Applying one is the window manager's job.
*/

import Defaults
import SwiftUI

@MainActor
final class LayoutManager: ObservableObject {
    // Dependencies
    private let windowServices: WindowServices = WindowServices.shared
    private let logger = AppLogger.interface

    // Published State
    @Published var layouts: [Layout] = [] {
        didSet {
            saveLayouts()
        }
    }

    init() {
        self.layouts = LayoutManager.loadLayouts()
        logger.debug("Layout manager initialized with \(layouts.count) layouts")
    }

    // MARK: - Public Methods

    func createLayout(name: String) -> Layout? {
        guard isLayoutNameUnique(name) else {
            logger.warning("Attempted to create layout with non-unique name: \(name)")
            return nil
        }

        let currentWindows = windowServices.windowStorage.collectWindows()
        let layout = Layout(name: name, windows: currentWindows)

        layouts.append(layout)

        logger.info("Created new layout '\(name)' with \(currentWindows.count) windows")
        return layout
    }

    func updateLayout(id: UUID, name: String? = nil) {
        guard let index = layouts.firstIndex(where: { $0.id == id }) else {
            logger.warning("Attempted to update non-existent layout: \(id)")
            return
        }

        var layout = layouts[index]

        if let name = name {
            guard isLayoutNameUnique(name, excludingId: id) else {
                logger.warning("Attempted to update layout with non-unique name: \(name)")
                return
            }
            layout.update(name: name)
        } else {
            let currentWindows = windowServices.windowStorage.collectWindows()
            layout.update(windows: currentWindows)
            logger.info("Updated layout '\(layout.name)' with \(currentWindows.count) windows")
        }

        layouts[index] = layout
    }

    func setOpensWithWindows(id: UUID, _ opensWithWindows: Bool) {
        guard let index = layouts.firstIndex(where: { $0.id == id }) else {
            logger.warning("Attempted to update non-existent layout: \(id)")
            return
        }
        layouts[index].update(opensWithWindows: opensWithWindows)
        logger.info("Layout '\(layouts[index].name)' opens with its windows: \(opensWithWindows)")
    }

    func deleteLayout(id: UUID) {
        guard layouts.contains(where: { $0.id == id }) else {
            logger.warning("Attempted to delete non-existent layout: \(id)")
            return
        }

        let layoutName = layouts.first(where: { $0.id == id })?.name ?? "Unknown"
        layouts.removeAll(where: { $0.id == id })

        if Defaults[.launchLayoutUUID] == id {
            Defaults[.launchLayoutUUID] = nil
        }

        logger.info("Deleted layout '\(layoutName)'")
    }

    /// Why these layouts cannot be imported, or nil if they can.
    static func problem(importing imported: [LayoutJSON]) -> String? {
        if imported.contains(where: { $0.name.isEmpty }) {
            return "Layout names cannot be empty"
        }
        if Set(imported.map { $0.name.lowercased() }).count != imported.count {
            return "Layout names must be unique (case-insensitive)"
        }
        return nil
    }

    /// Replaces every layout with the imported ones. A layout whose name is kept
    /// keeps its identity, so "apply layout on launch" still points to it.
    func replaceLayouts(with imported: [LayoutJSON]) {
        layouts = imported.map { entry in
            let match = layouts.first { $0.name.lowercased() == entry.name.lowercased() }
            guard var layout = match else {
                return Layout(
                    name: entry.name, windows: entry.windows,
                    opensWithWindows: entry.opensWithWindows)
            }
            layout.update(
                name: entry.name, windows: entry.windows,
                opensWithWindows: entry.opensWithWindows)
            return layout
        }

        if let launch = Defaults[.launchLayoutUUID], !layouts.contains(where: { $0.id == launch }) {
            Defaults[.launchLayoutUUID] = nil
        }
        logger.info("Imported \(layouts.count) layouts")
    }

    /// Every layout as the text shown by the JSON editor.
    func exportJSON() -> String {
        Self.text(for: layouts.map(Self.entry), otherwise: "[]")
    }

    /// One layout as the text shown by the JSON editor, or nil if it is gone.
    func exportJSON(id: UUID) -> String? {
        guard let layout = layouts.first(where: { $0.id == id }) else { return nil }
        return Self.text(for: Self.entry(for: layout), otherwise: "{}")
    }

    /// Replaces one layout with the one in the text, keeping its identity, so
    /// "apply layout on launch" still points to it. Returns why not, if it
    /// cannot; nothing changes then.
    func importJSON(_ text: String, into id: UUID) -> String? {
        let entry: LayoutJSON
        do {
            entry = try JSONDecoder().decode(
                LayoutJSON.self, from: Data(text.withStraightQuotes.utf8))
        } catch {
            logger.logError(error, context: "Failed to import a layout from JSON")
            return "JSON Error: \(error.localizedDescription)"
        }

        if entry.name.isEmpty {
            return "Layout names cannot be empty"
        }
        if !isLayoutNameUnique(entry.name, excludingId: id) {
            return "Another layout is already called '\(entry.name)'"
        }
        guard let index = layouts.firstIndex(where: { $0.id == id }) else {
            return "This layout no longer exists"
        }

        layouts[index].update(
            name: entry.name, windows: entry.windows, opensWithWindows: entry.opensWithWindows)
        logger.info("Imported layout '\(entry.name)' with \(entry.windows.count) windows")
        return nil
    }

    private static func entry(for layout: Layout) -> LayoutJSON {
        LayoutJSON(
            name: layout.name, windows: layout.windows, opensWithWindows: layout.opensWithWindows)
    }

    private static func text(for value: some Encodable, otherwise fallback: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = (try? encoder.encode(value)) ?? Data(fallback.utf8)
        return String(decoding: data, as: UTF8.self)
    }

    /// Replaces the layouts with those in the text. Returns why not, if it cannot;
    /// nothing changes then.
    func importJSON(_ text: String) -> String? {
        let imported: [LayoutJSON]
        do {
            imported = try JSONDecoder().decode(
                [LayoutJSON].self, from: Data(text.withStraightQuotes.utf8))
        } catch {
            logger.logError(error, context: "Failed to import layouts from JSON")
            return "JSON Error: \(error.localizedDescription)"
        }

        if let problem = Self.problem(importing: imported) {
            return problem
        }
        replaceLayouts(with: imported)
        return nil
    }

    /// The layout chosen to apply when Overview starts, if it still exists.
    var launchLayout: Layout? {
        guard let uuid = Defaults[.launchLayoutUUID] else { return nil }
        return layouts.first { $0.id == uuid }
    }

    func isLayoutNameUnique(_ name: String, excludingId: UUID? = nil) -> Bool {
        return layouts.allSatisfy {
            !($0.name.lowercased() == name.lowercased() && $0.id != excludingId)
        }
    }

    func resetToDefaults() {
        logger.debug("Resetting layout storage")
        layouts.removeAll()
        Defaults[.storedLayouts] = nil
        logger.info("Layout storage reset completed")
    }

    // MARK: - Private Methods

    private func saveLayouts() {
        do {
            let encodedLayouts = try JSONEncoder().encode(layouts)
            Defaults[.storedLayouts] = encodedLayouts
            logger.debug("Saved \(layouts.count) layouts to user defaults")
        } catch {
            logger.logError(error, context: "Failed to encode layouts")
        }
    }

    private static func loadLayouts() -> [Layout] {
        StoredJSON.load([Layout].self, from: .storedLayouts) ?? []
    }
}

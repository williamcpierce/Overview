/*
 Shortcut/ShortcutStorage.swift
 Overview
*/

import Defaults
import KeyboardShortcuts
import SwiftUI

@MainActor
final class ShortcutStorage: ObservableObject {
    // Dependencies
    private let logger = AppLogger.settings

    // Published State
    @Published var shortcuts: [Shortcut] {
        didSet {
            saveShortcuts()
        }
    }

    init() {
        self.shortcuts = ShortcutStorage.loadShortcuts()
        logger.debug("Keyboard shortcut initialized with \(shortcuts.count) shortcuts")
    }

    // MARK: - Public Methods

    func createShortcut(windowTitles: [String]) -> Shortcut? {
        let shortcut = Shortcut(windowTitles: windowTitles, shortcutName: Self.newName())
        shortcuts.append(shortcut)

        logger.info(
            "Added new keyboard shortcut for windows: '\(windowTitles.joined(separator: ", "))'")
        return shortcut
    }

    func updateShortcut(id: UUID, windowTitles: [String]) {
        guard let index = shortcuts.firstIndex(where: { $0.id == id }) else {
            logger.warning("Attempted to update non-existent shortcut: \(id)")
            return
        }

        var shortcut = shortcuts[index]
        shortcut.windowTitles = windowTitles
        shortcuts[index] = shortcut
        logger.info(
            "Updated window titles for shortcut: '\(windowTitles.joined(separator: ", "))'")
    }

    func updateShortcut(id: UUID, isEnabled: Bool) {
        guard let index = shortcuts.firstIndex(where: { $0.id == id }) else {
            logger.warning("Attempted to update non-existent shortcut: \(id)")
            return
        }

        var shortcut = shortcuts[index]
        shortcut.isEnabled = isEnabled
        shortcuts[index] = shortcut
        logger.info(
            "\(isEnabled ? "Enabled" : "Disabled") shortcut for windows: '\(shortcut.windowTitles.joined(separator: ", "))'"
        )
    }

    func deleteShortcut(id: UUID) {
        guard let shortcut = shortcuts.first(where: { $0.id == id }) else {
            logger.warning("Attempted to delete non-existent shortcut: \(id)")
            return
        }
        let windowTitles = shortcut.windowTitles
        KeyboardShortcuts.reset(shortcut.shortcutName)
        shortcuts.removeAll(where: { $0.id == id })

        logger.info(
            "Removed shortcut for windows: '\(windowTitles.joined(separator: ", "))'"
        )
    }

    /// Every window shortcut as the text shown by the JSON editor.
    func exportJSON() -> String {
        ShortcutJSON.text(for: shortcuts)
    }

    /// Replaces the window shortcuts with those in the text. Returns why not, if
    /// it cannot; nothing changes then.
    func importJSON(_ text: String) -> String? {
        do {
            replaceShortcuts(with: try ShortcutJSON.entries(fromText: text))
            return nil
        } catch {
            logger.logError(error, context: "Failed to import window shortcuts from JSON")
            return error.localizedDescription
        }
    }

    /// A shortcut whose id is kept keeps its keys. One with no id, or an id that
    /// is not in use, is new and has no keys yet. Shortcuts left out are deleted.
    func replaceShortcuts(with entries: [ShortcutJSON]) {
        let keptIDs = Set(entries.compactMap(\.id))
        for removed in shortcuts where !keptIDs.contains(removed.id) {
            KeyboardShortcuts.reset(removed.shortcutName)
        }

        shortcuts = entries.map { entry in
            guard let id = entry.id, var shortcut = shortcuts.first(where: { $0.id == id })
            else {
                return Shortcut(
                    windowTitles: entry.windowTitles, shortcutName: Self.newName(),
                    isEnabled: entry.isEnabled)
            }
            shortcut.windowTitles = entry.windowTitles
            shortcut.isEnabled = entry.isEnabled
            return shortcut
        }
        logger.info("Imported \(shortcuts.count) window shortcuts")
    }

    func resetToDefaults() {
        logger.debug("Resetting shortcut storage")
        let shortcutsToReset = shortcuts
        shortcutsToReset.forEach { shortcut in
            KeyboardShortcuts.reset(shortcut.shortcutName)
        }
        shortcuts = []
        Defaults[.storedShortcuts] = nil
        logger.info("Shortcut storage reset completed")
    }

    // MARK: - Private Methods

    private static func newName() -> KeyboardShortcuts.Name {
        KeyboardShortcuts.Name("windowShortcut_\(UUID().uuidString)")
    }

    private func saveShortcuts() {
        do {
            let encodedShortcuts = try JSONEncoder().encode(shortcuts)
            Defaults[.storedShortcuts] = encodedShortcuts
            logger.debug("Saved \(shortcuts.count) shortcuts to user defaults")
        } catch {
            logger.logError(error, context: "Failed to encode shortcuts")
        }
    }

    private static func loadShortcuts() -> [Shortcut] {
        StoredJSON.load([Shortcut].self, from: .storedShortcuts) ?? []
    }
}

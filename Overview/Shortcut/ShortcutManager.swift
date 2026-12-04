/*
 Shortcut/ShortcutManager.swift
 Overview
*/

import Combine
import KeyboardShortcuts
import SwiftUI

@MainActor
final class ShortcutManager: ObservableObject {
    // Dependencies
    private let sourceManager: SourceManager
    private let previewManager: PreviewManager
    private let registry: HotkeyRegistry
    private let logger = AppLogger.shortcuts

    // Published State
    @Published var shortcutStorage: ShortcutStorage

    // Private State
    private var cancellables = Set<AnyCancellable>()

    /// Supplies the sources of the open previews, in on-screen order.
    var cycleTargets: () -> [CycleTarget] = { [] }

    /// Edit mode as it was before the hold shortcut was pressed.
    private var editModeBeforeHold: Bool?

    init(
        sourceManager: SourceManager,
        previewManager: PreviewManager,
        registry: HotkeyRegistry? = nil
    ) {
        self.sourceManager = sourceManager
        self.previewManager = previewManager
        self.registry = registry ?? SystemHotkeyRegistry()
        self.shortcutStorage = ShortcutStorage()
        setupShortcuts()
    }

    private func setupShortcuts() {
        setupHideAllPreviewsShortcut()
        setupPreviewCycleShortcuts()
        setupHoldToEditShortcut()

        // Published before the list changes, so the new list is the value passed.
        shortcutStorage.$shortcuts
            .sink { [weak self] shortcuts in self?.registerWindowShortcuts(shortcuts) }
            .store(in: &cancellables)
    }

    /// Enables each window shortcut with its handler, or disables it.
    private func registerWindowShortcuts(_ shortcuts: [Shortcut]) {
        for shortcut in shortcuts {
            if shortcut.isEnabled {
                setupShortcutObserver(for: shortcut)
            } else {
                registry.disable(shortcut.shortcutName)
            }
        }
    }

    private func setupHideAllPreviewsShortcut() {
        registry.onKeyDown(for: .toggleHideAllPreviews) { [weak self] in
            Task { @MainActor in
                self?.previewManager.hideAllPreviews.toggle()
            }
        }
    }

    private func setupHoldToEditShortcut() {
        registry.onKeyDown(for: .holdToEditPreviews) { [weak self] in
            Task { @MainActor in
                guard let self, self.editModeBeforeHold == nil else { return }
                self.editModeBeforeHold = self.previewManager.editModeEnabled
                self.previewManager.editModeEnabled = true
            }
        }

        registry.onKeyUp(for: .holdToEditPreviews) { [weak self] in
            Task { @MainActor in
                guard let self, let earlier = self.editModeBeforeHold else { return }
                self.previewManager.editModeEnabled = earlier
                self.editModeBeforeHold = nil
            }
        }
    }

    private func setupPreviewCycleShortcuts() {
        let directions: [(KeyboardShortcuts.Name, Bool)] = [
            (.cyclePreviewsForward, true), (.cyclePreviewsBackward, false),
        ]

        for (name, forward) in directions {
            registry.onKeyDown(for: name) { [weak self] in
                Task { @MainActor in
                    self?.cyclePreviews(forward: forward)
                }
            }
        }
    }

    func cyclePreviews(forward: Bool) {
        let target = PreviewCycle.nextTarget(
            in: cycleTargets(),
            focusedProcessID: sourceManager.focusedProcessId,
            focusedWindowID: sourceManager.focusedWindowId,
            forward: forward
        )

        guard let target else {
            logger.debug("No previewed windows to cycle through")
            return
        }

        target.focus()
        PointerNudge.afterSwitching()
    }

    private func setupShortcutObserver(for shortcut: Shortcut) {
        guard shortcut.isEnabled else { return }

        // This runs again after every change to the shortcut list. Enable the name,
        // since a disabled one stays disabled, and drop the earlier handler, since
        // handlers accumulate and each press would otherwise act several times.
        registry.enable(shortcut.shortcutName)
        registry.removeHandler(for: shortcut.shortcutName)
        registry.onKeyDown(for: shortcut.shortcutName) { [weak self] in
            guard let self = self else { return }
            Task { @MainActor in
                self.activateSourceWindow(for: shortcut)
            }
        }
    }

    private func findCurrentlyFocusedTitle(in titles: [String]) -> String? {
        guard let focusedProcessId = sourceManager.focusedProcessId else {
            logger.debug("No focused process ID found")
            return nil
        }

        logger.debug("Checking for focused window in process: \(focusedProcessId)")

        // The window in use, where it is known, before any other of its process.
        if let focusedWindowId = sourceManager.focusedWindowId,
            let title = sourceManager.sourceTitles[
                SourceManager.SourceID(processID: focusedProcessId, windowID: focusedWindowId)],
            titles.contains(title)
        {
            return title
        }

        for (sourceId, title) in sourceManager.sourceTitles
        where sourceId.processID == focusedProcessId {
            if titles.contains(title) {
                logger.debug("Found matching focused title: '\(title)'")
                return title
            }
        }

        if let name = NSRunningApplication(processIdentifier: focusedProcessId)?.localizedName,
            titles.contains(name)
        {
            return name
        }

        return nil
    }

    /// The order to try a shortcut's titles in: those after the focused title
    /// first, wrapping around, and the focused title itself last.
    static func focusOrder(of titles: [String], after currentTitle: String?) -> [String] {
        guard let currentTitle, let index = titles.firstIndex(of: currentTitle) else {
            return titles
        }

        return Array(titles[(index + 1)...] + titles[...index])
    }

    private func activateSourceWindow(for shortcut: Shortcut) {
        let titles = shortcut.windowTitles
        guard !titles.isEmpty else {
            logger.warning("No window titles specified for shortcut")
            return
        }

        let currentTitle = findCurrentlyFocusedTitle(in: titles)

        for title in Self.focusOrder(of: titles, after: currentTitle) {
            if focusWindow(withTitle: title) {
                return
            }
        }

        logger.warning("Failed to focus any window for shortcut: \(titles)")
    }

    private func focusWindow(withTitle title: String) -> Bool {
        let activated = sourceManager.focusSource(withTitle: title)
        if activated {
            PointerNudge.afterSwitching()
            logger.info("Window focused via shortcut: '\(title)'")
            return true
        }
        logger.debug("Failed to focus window: '\(title)'")
        return false
    }

    func resetShortcuts() {
        logger.debug("Resetting shortcut manager")
        shortcutStorage.resetToDefaults()
        KeyboardShortcuts.reset(
            .toggleHideAllPreviews, .cyclePreviewsForward, .cyclePreviewsBackward,
            .holdToEditPreviews)
        self.objectWillChange.send()
        logger.info("Shortcut manager reset completed")
    }
}

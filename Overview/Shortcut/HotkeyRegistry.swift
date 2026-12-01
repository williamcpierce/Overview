/*
 Shortcut/HotkeyRegistry.swift
 Overview

 The global hotkey operations Overview relies on, so that tests can observe
 how they are used without registering real hotkeys.
*/

import KeyboardShortcuts

@MainActor
protocol HotkeyRegistry {
    func enable(_ name: KeyboardShortcuts.Name)
    func disable(_ name: KeyboardShortcuts.Name)
    func removeHandler(for name: KeyboardShortcuts.Name)
    func onKeyDown(for name: KeyboardShortcuts.Name, action: @escaping () -> Void)
    func onKeyUp(for name: KeyboardShortcuts.Name, action: @escaping () -> Void)
}

struct SystemHotkeyRegistry: HotkeyRegistry {
    func enable(_ name: KeyboardShortcuts.Name) {
        KeyboardShortcuts.enable(name)
    }

    func disable(_ name: KeyboardShortcuts.Name) {
        KeyboardShortcuts.disable(name)
    }

    func removeHandler(for name: KeyboardShortcuts.Name) {
        KeyboardShortcuts.removeHandler(for: name)
    }

    func onKeyDown(for name: KeyboardShortcuts.Name, action: @escaping () -> Void) {
        KeyboardShortcuts.onKeyDown(for: name, action: action)
    }

    func onKeyUp(for name: KeyboardShortcuts.Name, action: @escaping () -> Void) {
        KeyboardShortcuts.onKeyUp(for: name, action: action)
    }
}

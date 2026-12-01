/*
 Shortcut/Settings/ShortcutSettingsKeys.swift
 Overview
*/

import Defaults
import Foundation

extension Defaults.Keys {
    static let storedShortcuts = Key<Data?>("storedShortcuts", default: nil)
}

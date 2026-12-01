/*
 Window/Extensions/NSWindowExtension.swift
 Overview

 SwiftUI creates the settings window and offers no handle to it, so it has to
 be recognised by its traits.
*/

import AppKit

extension NSWindow {
    var isSettingsWindow: Bool {
        // The style mask, or the frame autosave name SwiftUI gives it.
        styleMask.rawValue == 32771 || frameAutosaveName == "com_apple_SwiftUI_Settings_window"
    }
}

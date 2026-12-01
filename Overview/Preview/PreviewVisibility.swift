/*
 Preview/PreviewVisibility.swift
 Overview

 Decides whether a preview is shown, given its settings and the current focus.
*/

struct PreviewVisibility {
    var hideAllPreviews = false
    var isSelectingSource = false
    var isEditing = false
    var isOverviewActive = false
    var hidesInactiveApplications = false
    var isSourceAppFocused = false
    var hidesFocusedWindow = false
    var isSourceWindowFocused = false

    var isVisible: Bool {
        if hideAllPreviews { return false }
        if isSelectingSource || isEditing || isOverviewActive { return true }
        if hidesInactiveApplications && !isSourceAppFocused { return false }
        return !(hidesFocusedWindow && isSourceWindowFocused)
    }
}

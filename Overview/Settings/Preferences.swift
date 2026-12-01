/*
 Settings/Preferences.swift
 Overview

 Every preference the user can change. Resetting settings and the diagnostic
 report both work from this list, so a new setting belongs here.
*/

import Defaults

extension Defaults.Keys {
    static let preferenceNames: [String] = [
        // General
        saveWindowsOnQuit.name, restoreWindowsOnLaunch.name, rememberPreviewSources.name,
        createOnLaunch.name, showInDock.name, enableBetaUpdates.name,
        // Captures
        captureFrameRate.name, slowHiddenPreviews.name, closeOnCaptureStop.name,
        hideInactiveApplications.name, hideActiveWindow.name,
        // Windows
        windowOpacity.name, windowShadowEnabled.name, defaultWindowWidth.name,
        defaultWindowHeight.name, syncAspectRatio.name, aspectAdjustsWidth.name,
        keepPreviewsOnTop.name, assignPreviewsToAllDesktops.name, managedByMissionControl.name,
        // Overlays
        focusBorderEnabled.name, focusBorderWidth.name, focusBorderColor.name,
        sourceIconEnabled.name, sourceTitleEnabled.name, sourceTitleFontSize.name,
        sourceTitleBackgroundOpacity.name, sourceTitleAtTop.name, sourceTitleAlignment.name,
        sourceTitleType.name,
        // Layouts
        launchLayoutUUID.name, closeWindowsOnApply.name,
        // Sources
        filterMode.name, appFilterNames.name, titleFilterTerms.name,
        groupSourcesByApplication.name,
    ]
}

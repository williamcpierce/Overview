/*
 Settings/Preferences.swift
 Overview

 Every preference the user can change. Resetting settings and the diagnostic
 report both work from this list, so a new setting belongs here.
*/

import Defaults

extension Defaults.Keys {
    static let preferenceNames: [String] = [
        // Previews
        captureFrameRate.name, hideInactiveApplications.name, hideActiveWindow.name,
        slowHiddenPreviews.name,
        // Windows
        windowOpacity.name, defaultWindowWidth.name, defaultWindowHeight.name,
        windowShadowEnabled.name, syncAspectRatio.name, aspectAdjustsWidth.name,
        keepPreviewsOnTop.name, managedByMissionControl.name, assignPreviewsToAllDesktops.name,
        createOnLaunch.name, closeOnCaptureStop.name, saveWindowsOnQuit.name,
        restoreWindowsOnLaunch.name, rememberPreviewSources.name,
        // Overlays
        focusBorderEnabled.name, focusBorderWidth.name, focusBorderColor.name,
        sourceIconEnabled.name, sourceTitleEnabled.name, sourceTitleFontSize.name,
        sourceTitleBackgroundOpacity.name, sourceTitleLocation.name, sourceTitleAlignment.name,
        sourceTitleType.name,
        // Layouts
        launchLayoutUUID.name, closeWindowsOnApply.name,
        // Sources
        filterMode.name, appFilterNames.name, titleFilterTerms.name,
        groupSourcesByApplication.name,
        // Updates
        enableBetaUpdates.name,
    ]
}

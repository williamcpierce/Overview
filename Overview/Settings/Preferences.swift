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
        showInDock.name, saveWindowsOnQuit.name, restoreWindowsOnLaunch.name,
        rememberPreviewSources.name, createOnLaunch.name, enableBetaUpdates.name,
        // Previews
        windowOpacity.name, windowShadowEnabled.name, defaultWindowWidth.name,
        defaultWindowHeight.name, syncAspectRatio.name, aspectAdjustsWidth.name,
        keepPreviewsOnTop.name, assignPreviewsToAllDesktops.name, managedByMissionControl.name,
        hideInactiveApplications.name, hideActiveWindow.name,
        // Overlays
        focusBorderEnabled.name, focusBorderWidth.name, focusBorderColor.name,
        sourceIconEnabled.name, sourceTitleEnabled.name, sourceTitleFontSize.name,
        sourceTitleBackgroundOpacity.name, sourceTitleAtTop.name, sourceTitleAlignment.name,
        sourceTitleType.name, sourceTitleTrimmedPrefixes.name, audioMeterEnabled.name,
        audioMeterColor.name, audioMeterHold.name, audioMeterSize.name,
        audioMeterBackgroundOpacity.name,
        // Capture
        captureFrameRate.name, slowHiddenPreviews.name, slowFocusedPreviews.name,
        closeOnCaptureStop.name, groupSourcesByApplication.name, filterMode.name,
        appFilterNames.name, titleFilterTerms.name, titlePollingRate.name,
        // Switching
        switchesToExactWindow.name, nudgesPointerAfterSwitching.name,
        minimizesOtherSourcesOnSwitch.name,
        // Layouts
        launchLayoutUUID.name, closeWindowsOnApply.name,
    ]
}

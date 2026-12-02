/*
 Overlay/Settings/OverlaySettingsKeys.swift
 Overview
*/

import Defaults
import SwiftUI

extension Defaults.Keys {
    // Focus Border Settings
    static let focusBorderEnabled = Key<Bool>("showFocusedBorder", default: true)
    static let focusBorderWidth = Key<Double>("focusBorderWidth", default: 5.0)
    static let focusBorderColor = Key<Color>("focusBorderColor", default: .gray)

    // Application Icon Settings
    static let sourceIconEnabled = Key<Bool>("showSourceIcon", default: false)

    // Audio Meter Settings
    static let audioMeterEnabled = Key<Bool>("showAudioMeter", default: false)
    static let audioMeterColor = Key<Color>("audioMeterColor", default: .green)
    static let audioMeterHold = Key<AudioMeterHold>("audioMeterHold", default: .untilSwitchedTo)

    // Source Title Settings
    static let sourceTitleEnabled = Key<Bool>("showWindowTitle", default: true)
    static let sourceTitleFontSize = Key<Double>("titleFontSize", default: 12.0)
    static let sourceTitleBackgroundOpacity = Key<Double>("titleBackgroundOpacity", default: 0.4)
    /// True for the top of the preview.
    static let sourceTitleAtTop = Key<Bool>("windowTitleLocation", default: true)
    static let sourceTitleType = Key<TitleType>("sourceTitleType", default: .windowTitle)
    static let sourceTitleAlignment = Key<TitleAlignment>("sourceTitleAlignment", default: .left)
}

enum TitleAlignment: String, CaseIterable, Defaults.Serializable {
    case left
    case center
    case right
}

/// How long the audio meter keeps showing a sound after it ends. Switching to the
/// source always clears it.
enum AudioMeterHold: String, CaseIterable, Defaults.Serializable {
    case untilSwitchedTo
    case tenSeconds
    case thirtySeconds
    case oneMinute

    /// Nil when only switching to the source clears it.
    var duration: TimeInterval? {
        switch self {
        case .untilSwitchedTo: return nil
        case .tenSeconds: return 10
        case .thirtySeconds: return 30
        case .oneMinute: return 60
        }
    }
}

enum TitleType: String, Defaults.Serializable {
    case windowTitle = "windowTitle"
    case appName = "appName"
    case fullTitle = "fullTitle"
}

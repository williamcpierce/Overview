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
    static let audioMeterSize = Key<AudioMeterSize>("audioMeterSize", default: .small)
    static let audioMeterBackgroundOpacity = Key<Double>(
        "audioMeterBackgroundOpacity", default: 0.35)

    // Source Title Settings
    static let sourceTitleEnabled = Key<Bool>("showWindowTitle", default: true)
    static let sourceTitleFontSize = Key<Double>("titleFontSize", default: 12.0)
    static let sourceTitleBackgroundOpacity = Key<Double>("titleBackgroundOpacity", default: 0.4)
    /// True for the top of the preview.
    static let sourceTitleAtTop = Key<Bool>("windowTitleLocation", default: true)
    static let sourceTitleType = Key<TitleType>("sourceTitleType", default: .windowTitle)
    static let sourceTitleAlignment = Key<TitleAlignment>("sourceTitleAlignment", default: .left)
    /// Prefixes removed from the start of the window title shown on a preview.
    static let sourceTitleTrimmedPrefixes = Key<[String]>("sourceTitleTrimmedPrefixes", default: [])
}

enum TitleAlignment: String, CaseIterable, Defaults.Serializable {
    case left
    case center
    case right
}

/// How long the audio meter keeps showing a sound after it ends: until the source
/// is switched to, or for a time, whatever is switched to.
enum AudioMeterHold: String, CaseIterable, Defaults.Serializable {
    case untilSwitchedTo
    case tenSeconds
    case thirtySeconds
    case oneMinute

    /// Whether switching to the source clears what is kept. Then the sound of the
    /// source in use is not kept either, since it is being looked at.
    var clearsOnSwitch: Bool { self == .untilSwitchedTo }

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

/// How large the audio meter is drawn: its bars and plate are scaled together.
enum AudioMeterSize: String, CaseIterable, Defaults.Serializable {
    case small
    case medium
    case large

    var scale: CGFloat {
        switch self {
        case .small: return 1
        case .medium: return 1.5
        case .large: return 2
        }
    }
}

enum TitleType: String, Defaults.Serializable {
    case windowTitle = "windowTitle"
    case appName = "appName"
    case fullTitle = "fullTitle"
}

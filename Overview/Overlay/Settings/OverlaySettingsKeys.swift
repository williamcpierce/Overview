/*
 Overlay/Settings/OverlaySettingsKeys.swift
 Overview

 Created by William Pierce on 1/12/25.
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

    // Source Title Settings
    static let sourceTitleEnabled = Key<Bool>("showWindowTitle", default: true)
    static let sourceTitleFontSize = Key<Double>("titleFontSize", default: 12.0)
    static let sourceTitleBackgroundOpacity = Key<Double>("titleBackgroundOpacity", default: 0.4)
    static let sourceTitleLocation = Key<Bool>("windowTitleLocation", default: true)
    static let sourceTitleType = Key<TitleType>("sourceTitleType", default: .windowTitle)
    static let sourceTitleAlignment = Key<TitleAlignment>("sourceTitleAlignment", default: .left)
}

enum TitleAlignment: String, CaseIterable, Defaults.Serializable {
    case left
    case center
    case right
}

enum TitleType: String, Defaults.Serializable {
    case windowTitle = "windowTitle"
    case appName = "appName"
    case fullTitle = "fullTitle"
}

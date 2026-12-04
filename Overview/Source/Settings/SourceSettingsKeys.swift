/*
 Source/Settings/SourceSettingsKeys.swift
 Overview
*/

import Defaults
import Foundation

extension Defaults.Keys {
    static let appFilterNames = Key<[String]>("appFilterNames", default: [])
    static let groupSourcesByApplication = Key<Bool>("groupSourcesByApplication", default: true)
    static let titleFilterTerms = Key<[String]>("titleFilterTerms", default: [])
    static let filterMode = Key<Bool>("isFilterBlocklist", default: FilterMode.blocklist)
    static let titlePollingRate = Key<Double>("titlePollingRate", default: TitlePolling.defaultRate)
    static let switchesToExactWindow = Key<Bool>("switchesToExactWindow", default: true)
    static let nudgesPointerAfterSwitching = Key<Bool>(
        "nudgesPointerAfterSwitching", default: false)
    static let minimizesOtherSourcesOnSwitch = Key<Bool>(
        "minimizesOtherSourcesOnSwitch", default: false)
}

/// How often the window server is asked for every window's title and size, in
/// times a second.
enum TitlePolling {
    static let range: ClosedRange<Double> = 1...10
    static let defaultRate: Double = 2

    /// The time between checks for a rate, which is kept within the range in case a
    /// stored value is not.
    static func interval(forRate rate: Double) -> TimeInterval {
        1 / min(max(rate, range.lowerBound), range.upperBound)
    }
}

enum FilterMode {
    static let allowlist: Bool = false
    static let blocklist: Bool = true
}

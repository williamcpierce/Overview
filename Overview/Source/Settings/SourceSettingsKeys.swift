/*
 Source/Settings/SourceSettingsKeys.swift
 Overview
*/

import Defaults

extension Defaults.Keys {
    static let appFilterNames = Key<[String]>("appFilterNames", default: [])
    static let groupSourcesByApplication = Key<Bool>("groupSourcesByApplication", default: true)
    static let titleFilterTerms = Key<[String]>("titleFilterTerms", default: [])
    static let filterMode = Key<Bool>("isFilterBlocklist", default: FilterMode.blocklist)
    static let switchesToExactWindow = Key<Bool>("switchesToExactWindow", default: true)
    static let nudgesPointerAfterSwitching = Key<Bool>(
        "nudgesPointerAfterSwitching", default: false)
    static let minimizesOtherSourcesOnSwitch = Key<Bool>(
        "minimizesOtherSourcesOnSwitch", default: false)
}

enum FilterMode {
    static let allowlist: Bool = false
    static let blocklist: Bool = true
}

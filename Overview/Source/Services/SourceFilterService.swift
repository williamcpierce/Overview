/*
 Source/Services/SourceFilterService.swift
 Overview

 Decides which windows may be offered as sources: not Overview's own, small or
 system windows, and those the filter in Settings > Capture allows.
*/

import ScreenCaptureKit

/// The properties of a window that source filtering looks at.
protocol FilterableWindow {
    var title: String? { get }
    var frame: CGRect { get }
    var windowLayer: Int { get }
    var bundleIdentifier: String? { get }
    var applicationName: String? { get }
}

extension SCWindow: FilterableWindow {
    var bundleIdentifier: String? { owningApplication?.bundleIdentifier }
    var applicationName: String? { owningApplication?.applicationName }
}

final class SourceFilterService {
    // Dependencies
    private let logger = AppLogger.sources

    // Constants
    private let systemAppBundleIDs: Set<String> = Set([
        "com.apple.controlcenter",
        "com.apple.notificationcenterui",
        "com.apple.WindowManager",
    ])

    private let ownBundleIdentifier: String?

    init(ownBundleIdentifier: String? = Bundle.main.bundleIdentifier) {
        self.ownBundleIdentifier = ownBundleIdentifier
    }

    // MARK: - Public Methods

    func filterSources<Source: FilterableWindow>(
        _ sources: [Source],
        appFilterNames: [String],
        isFilterBlocklist: Bool,
        titleTerms: [String] = []
    ) -> [Source] {
        logger.debug("Starting source filtering: total=\(sources.count)")

        let filtered: [Source] = sources.filter { source in
            meetsBasicRequirements(source)
                && isNotSystemComponent(source)
                && passesFilter(
                    source, appFilterNames: appFilterNames, titleTerms: titleTerms,
                    isFilterBlocklist: isFilterBlocklist)
        }

        logger.debug(
            "Source filtering complete: valid=\(filtered.count), filtered=\(sources.count - filtered.count)"
        )
        return filtered
    }

    // MARK: - Private Methods

    private func meetsBasicRequirements(_ source: some FilterableWindow) -> Bool {
        let isValid: Bool =
            source.frame.height > 100
            && source.bundleIdentifier != ownBundleIdentifier
            && source.windowLayer == 0
            && source.title != nil
            && !source.title!.isEmpty

        return isValid
    }

    private func isNotSystemComponent(_ source: some FilterableWindow) -> Bool {
        let isNotDesktopView: Bool =
            source.bundleIdentifier != "com.apple.finder"
            || source.title != "Desktop"

        let isNotSystemUI: Bool =
            source.bundleIdentifier != "com.apple.systemuiserver"

        let isNotSystemApp: Bool = !systemAppBundleIDs.contains(
            source.bundleIdentifier ?? "")

        let isNotSystem: Bool = isNotDesktopView && isNotSystemUI && isNotSystemApp

        return isNotSystem
    }

    private func passesFilter(
        _ source: some FilterableWindow,
        appFilterNames: [String],
        titleTerms: [String],
        isFilterBlocklist: Bool
    ) -> Bool {
        // A source is listed if its application or part of its title matches.
        let isMatchedByFilter: Bool =
            appFilterNames.contains(source.applicationName ?? "")
            || titleTerms.contains { source.title?.localizedCaseInsensitiveContains($0) ?? false }

        let passesFilter: Bool = isFilterBlocklist ? !isMatchedByFilter : isMatchedByFilter

        return passesFilter
    }
}

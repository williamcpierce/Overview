/*
 Settings/Services/DiagnosticService.swift
 Overview

 Collects what is needed to investigate a problem into one JSON file, which the
 user chooses whether to share. It includes window titles.
*/

import Defaults
import KeyboardShortcuts
import SwiftUI

@MainActor
final class DiagnosticService {
    // Dependencies
    private let shortcutManager: ShortcutManager
    private let layoutManager: LayoutManager
    private let logger = AppLogger.interface

    /// Shown before a report is created.
    static let privacyNotice =
        "The report is saved in Documents > Overview. It includes the titles of "
        + "previewed windows, shortcuts and layouts, and recent activity, which can "
        + "contain names. Nothing is sent anywhere. Read it before sharing it, "
        + "especially in a public GitHub issue."

    init(shortcutManager: ShortcutManager, layoutManager: LayoutManager) {
        self.shortcutManager = shortcutManager
        self.layoutManager = layoutManager
    }

    // MARK: - Public Methods

    func generateDiagnosticReport() async throws -> String {
        logger.info("Generating diagnostic report")

        let report = DiagnosticReport(
            generatedAt: Self.timestamp(Date()),
            app: appDetails(),
            system: systemDetails(),
            screenRecordingAllowed: CGPreflightScreenCaptureAccess(),
            settings: settings(),
            previews: previews(),
            shortcuts: shortcuts(),
            savedWindows: savedWindows(),
            layouts: layouts(),
            recentLogs: LogHistory.shared.recent
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return String(decoding: try encoder.encode(report), as: UTF8.self)
    }

    /// - Parameter folder: Where to create the Overview folder; Documents if nil.
    func saveDiagnosticReport(_ report: String, in folder: URL? = nil) async throws -> URL {
        let documents =
            try folder
            ?? FileManager.default.url(
                for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        let directory = documents.appendingPathComponent("Overview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let name = "Overview-Diagnostic-\(Self.timestamp(Date(), format: "yyyy-MM-dd-HHmmss")).json"
        let url = directory.appendingPathComponent(name)
        try report.write(to: url, atomically: true, encoding: .utf8)
        logger.info("Diagnostic report saved: \(name)")

        return url
    }

    // MARK: - Private Methods

    private func appDetails() -> [String: String] {
        func value(_ key: String) -> String {
            Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "unknown"
        }

        return [
            "version": value("CFBundleShortVersionString"),
            "build": value("CFBundleVersion"),
            "bundleId": Bundle.main.bundleIdentifier ?? "unknown",
        ]
    }

    private func systemDetails() -> SystemDetails {
        let process = ProcessInfo.processInfo
        let device = MTLCreateSystemDefaultDevice()

        return SystemDetails(
            macOS: process.operatingSystemVersionString,
            processorCount: process.processorCount,
            physicalMemoryMB: Int(process.physicalMemory / 1_048_576),
            appMemoryMB: Self.residentMemory().map { Int($0 / 1_048_576) },
            thermalState: String(describing: process.thermalState.rawValue),
            uptimeHours: Int(process.systemUptime / 3600),
            graphics: device?.name,
            displays: NSScreen.screens.map { screen in
                let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
                let mode = (id as? CGDirectDisplayID).flatMap(CGDisplayCopyDisplayMode)
                return DisplayDetails(
                    width: Int(screen.frame.width), height: Int(screen.frame.height),
                    scale: screen.backingScaleFactor, refreshRate: Int(mode?.refreshRate ?? 0))
            }
        )
    }

    /// The memory this process currently occupies, in bytes.
    private static func residentMemory() -> UInt64? {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.resident_size : nil
    }

    /// Settings the user has changed or that have a default, as text.
    private func settings() -> [String: String] {
        var values: [String: String] = [:]
        for name in Defaults.Keys.preferenceNames {
            let value = UserDefaults.standard.object(forKey: name)
            // Saved layouts and archived values are not readable as they are.
            if let value, !(value is Data) {
                values[name] = String(describing: value)
            }
        }

        values["automaticUpdateChecks"] = String(
            UserDefaults.standard.object(forKey: "SUEnableAutomaticChecks") as? Bool
                ?? Bundle.main.object(forInfoDictionaryKey: "SUEnableAutomaticChecks") as? Bool
                ?? false)
        return values
    }

    private func previews() -> [PreviewDetails] {
        NSApp.windows
            .filter {
                $0.contentView?.ancestorOrSelf(ofType: NSHostingView<PreviewView>.self) != nil
            }
            .map { window in
                PreviewDetails(
                    frame: SavedWindow(frame: window.frame),
                    screen: window.screen.flatMap { NSScreen.screens.firstIndex(of: $0) },
                    visible: window.isVisible,
                    level: window.level.rawValue)
            }
    }

    private func shortcuts() -> [ShortcutDetails] {
        shortcutManager.shortcutStorage.shortcuts.map { shortcut in
            ShortcutDetails(
                windowTitles: shortcut.windowTitles,
                keys: KeyboardShortcuts.getShortcut(for: shortcut.shortcutName)?.description,
                enabled: shortcut.isEnabled)
        }
    }

    private func savedWindows() -> [SavedWindow] {
        StoredJSON.load([SavedWindow].self, from: .storedWindows) ?? []
    }

    private func layouts() -> [LayoutDetails] {
        layoutManager.layouts.map { layout in
            LayoutDetails(
                name: layout.name,
                windows: layout.windows,
                updatedAt: Self.timestamp(layout.updatedAt),
                appliedOnLaunch: layout.id == Defaults[.launchLayoutUUID])
        }
    }

    private static func timestamp(_ date: Date, format: String = "yyyy-MM-dd HH:mm:ss") -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}

// MARK: - Report Models

struct DiagnosticReport: Codable {
    let generatedAt: String
    let app: [String: String]
    let system: SystemDetails
    let screenRecordingAllowed: Bool
    let settings: [String: String]
    let previews: [PreviewDetails]
    let shortcuts: [ShortcutDetails]
    let savedWindows: [SavedWindow]
    let layouts: [LayoutDetails]
    let recentLogs: [String]
}

struct SystemDetails: Codable {
    let macOS: String
    let processorCount: Int
    let physicalMemoryMB: Int
    let appMemoryMB: Int?
    let thermalState: String
    let uptimeHours: Int
    let graphics: String?
    let displays: [DisplayDetails]
}

struct DisplayDetails: Codable {
    let width: Int
    let height: Int
    let scale: Double
    let refreshRate: Int
}

struct PreviewDetails: Codable {
    let frame: SavedWindow
    let screen: Int?
    let visible: Bool
    let level: Int
}

struct ShortcutDetails: Codable {
    let windowTitles: [String]
    let keys: String?
    let enabled: Bool
}

struct LayoutDetails: Codable {
    let name: String
    let windows: [SavedWindow]
    let updatedAt: String
    let appliedOnLaunch: Bool
}

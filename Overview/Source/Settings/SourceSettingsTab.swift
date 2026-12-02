/*
 Source/Settings/SourceSettingsTab.swift
 Overview

 The Capture tab: how previews are captured, and which windows the source
 list offers.
*/

import Defaults
import SwiftUI

struct SourceSettingsTab: View {
    // Dependencies
    private let logger = AppLogger.settings

    // Private State
    @State private var newAppName: String = ""
    @State private var newTitleTerm: String = ""

    // Source Settings
    @Default(.filterMode) private var filterMode
    @Default(.appFilterNames) private var appFilterNames
    @Default(.titleFilterTerms) private var titleFilterTerms

    var body: some View {
        Form {
            CaptureSettingsSection()

            Section {
                SettingsSectionHeader(
                    title: "Source List", info: .sourceList,
                    showWarning: filterMode == FilterMode.allowlist)

                Defaults.Toggle("Group by application", key: .groupSourcesByApplication)

                SettingsSubsection(title: "Filter") {
                    HStack {
                        Text("Filter mode")
                        Spacer()
                        Picker("Filter mode", selection: $filterMode) {
                            Text("Blocklist").tag(FilterMode.blocklist)
                            Text("Allowlist").tag(FilterMode.allowlist)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }

                    Text(Self.filterModeSummary(isBlocklist: isBlocklist))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section {
                SettingsSectionHeader(
                    title: Self.listTitle("Applications", isBlocklist: isBlocklist),
                    info: .sourceApplications)

                entries(appFilterNames, emptyText: "No applications") { name in
                    appFilterNames.removeAll { $0 == name }
                    logger.info("Removed app filter: '\(name)'")
                }
                SettingsList.AddRow(
                    placeholder: "Application name", text: $newAppName,
                    canAdd: Self.canAdd(newAppName, to: appFilterNames), add: addAppFilter)
            }

            Section {
                SettingsSectionHeader(
                    title: Self.listTitle("Window Titles", isBlocklist: isBlocklist),
                    info: .sourceTitles)

                entries(titleFilterTerms, emptyText: "No titles") { term in
                    titleFilterTerms.removeAll { $0 == term }
                }
                SettingsList.AddRow(
                    placeholder: "Part of a window title", text: $newTitleTerm,
                    canAdd: Self.canAdd(newTitleTerm, to: titleFilterTerms), add: addTitleTerm)
            }
        }
        .formStyle(.grouped)
    }

    private var isBlocklist: Bool { filterMode == FilterMode.blocklist }

    /// What the filter mode does, in words. Both lists below always apply, and a
    /// window matching either one is a match.
    static func filterModeSummary(isBlocklist: Bool) -> String {
        isBlocklist
            ? "A window is not offered if its application is in Blocked Applications, or its title contains anything in Blocked Window Titles."
            : "Only windows whose application is in Allowed Applications, or whose title contains anything in Allowed Window Titles, are offered."
    }

    /// The heading of a filter list, saying what the current mode does with it.
    static func listTitle(_ list: String, isBlocklist: Bool) -> String {
        "\(isBlocklist ? "Blocked" : "Allowed") \(list)"
    }

    // MARK: - Components

    @ViewBuilder
    private func entries(
        _ items: [String], emptyText: String, onRemove: @escaping (String) -> Void
    ) -> some View {
        if items.isEmpty {
            SettingsList.EmptyRow(text: emptyText)
        }
        ForEach(items, id: \.self) { item in
            HStack {
                Text(item)
                    .lineLimit(1)
                    .help(item)
                Spacer()
                SettingsList.RemoveButton { onRemove(item) }
            }
        }
    }

    /// Whether an entry can be added: not blank, and not already in the list.
    static func canAdd(_ entry: String, to list: [String]) -> Bool {
        let trimmed = entry.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && !list.contains(trimmed)
    }

    // MARK: - Actions

    private func addAppFilter() {
        guard Self.canAdd(newAppName, to: appFilterNames) else { return }
        let name = newAppName.trimmingCharacters(in: .whitespaces)
        logger.info("Adding app filter: '\(name)'")
        appFilterNames.append(name)
        newAppName = ""
    }

    private func addTitleTerm() {
        guard Self.canAdd(newTitleTerm, to: titleFilterTerms) else { return }
        let term = newTitleTerm.trimmingCharacters(in: .whitespaces)
        titleFilterTerms.append(term)
        newTitleTerm = ""
    }
}

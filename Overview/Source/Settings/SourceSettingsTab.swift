/*
 Source/Settings/SourceSettingsTab.swift
 Overview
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
            Section {
                SettingsSectionHeader(
                    title: "Filter", info: .sourceFilter,
                    showWarning: filterMode == FilterMode.allowlist)

                Picker("Filter mode", selection: $filterMode) {
                    Text("Blocklist").tag(FilterMode.blocklist)
                    Text("Allowlist").tag(FilterMode.allowlist)
                }
                .pickerStyle(.segmented)

                Text(Self.filterModeSummary(isBlocklist: filterMode == FilterMode.blocklist))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section {
                SettingsSectionHeader(title: "Applications", info: .sourceApplications)

                entries(appFilterNames, emptyText: "No applications") { name in
                    appFilterNames.removeAll { $0 == name }
                    logger.info("Removed app filter: '\(name)'")
                }
                addRow(placeholder: "Application name", text: $newAppName, action: addAppFilter)
            }

            Section {
                SettingsSectionHeader(title: "Window Titles", info: .sourceTitles)

                entries(titleFilterTerms, emptyText: "No titles") { term in
                    titleFilterTerms.removeAll { $0 == term }
                }
                addRow(placeholder: "Part of a title", text: $newTitleTerm, action: addTitleTerm)
            }

            Section {
                SettingsSectionHeader(title: "Source List", info: .sourceList)

                Defaults.Toggle("Group by application", key: .groupSourcesByApplication)
            }
        }
        .formStyle(.grouped)
    }

    /// What the filter mode does, in words.
    static func filterModeSummary(isBlocklist: Bool) -> String {
        isBlocklist
            ? "Windows matching an application or title below are not offered."
            : "Only windows matching an application or title below are offered."
    }

    // MARK: - Components

    @ViewBuilder
    private func entries(
        _ items: [String], emptyText: String, onRemove: @escaping (String) -> Void
    ) -> some View {
        if items.isEmpty {
            Text(emptyText)
                .foregroundColor(.secondary)
        }
        ForEach(items, id: \.self) { item in
            HStack {
                Text(item)
                    .lineLimit(1)
                    .help(item)
                Spacer()
                Button(action: { onRemove(item) }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Remove")
            }
        }
    }

    private func addRow(placeholder: String, text: Binding<String>, action: @escaping () -> Void)
        -> some View
    {
        HStack {
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .disableAutocorrection(true)
                .onSubmit(action)
            Button("Add", action: action)
                .disabled(text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    // MARK: - Actions

    private func addAppFilter() {
        let name = newAppName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !appFilterNames.contains(name) else { return }
        logger.info("Adding app filter: '\(name)'")
        appFilterNames.append(name)
        newAppName = ""
    }

    private func addTitleTerm() {
        let term = newTitleTerm.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty, !titleFilterTerms.contains(term) else { return }
        titleFilterTerms.append(term)
        newTitleTerm = ""
    }
}

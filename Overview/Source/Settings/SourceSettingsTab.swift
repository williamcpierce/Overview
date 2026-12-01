/*
 Source/Settings/SourceSettingsTab.swift
 Overview

 Created by William Pierce on 1/12/25.
*/

import Defaults
import SwiftUI

struct SourceSettingsTab: View {
    // Dependencies
    @ObservedObject var settingsManager: SettingsManager
    private let logger = AppLogger.settings

    // Private State
    @State private var newAppName: String = ""
    @State private var newTitleTerm: String = ""
    @State private var showingSourceFilterInfo: Bool = false

    // App Filter Settings
    @Default(.filterMode) private var filterMode
    @Default(.appFilterNames) private var appFilterNames
    @Default(.titleFilterTerms) private var titleFilterTerms

    var body: some View {
        Form {

            // MARK: - App Filter Section

            Section {
                HStack {
                    Text("Source Application Filter")
                        .font(.headline)
                    Spacer()
                    InfoPopover(
                        content: .sourceFilter,
                        isPresented: $showingSourceFilterInfo,
                        showWarning: filterMode == FilterMode.allowlist
                    )
                }
                .padding(.bottom, 4)

                VStack {
                    if appFilterNames.isEmpty {
                        List {
                            Text("No applications configured")
                                .foregroundColor(.secondary)
                        }
                    } else {
                        List(appFilterNames, id: \.self) { appName in
                            HStack {
                                Text(appName)
                                    .lineLimit(1)
                                    .help(appName)
                                Spacer()
                                Button(action: { removeAppFilter(appName) }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                HStack {
                    TextField("Application name", text: $newAppName)
                        .textFieldStyle(.roundedBorder)
                        .disableAutocorrection(true)
                    Button("Add") {
                        addAppFilter()
                    }
                    .disabled(newAppName.isEmpty)
                }
            }
            // MARK: - Title Filter Section

            Section {
                VStack(alignment: .leading) {
                    Text("Window Title Filter")
                        .font(.headline)
                    Text("Follows the filter mode below")
                        .foregroundColor(.secondary)
                }
                .padding(.bottom, 4)

                ForEach(titleFilterTerms, id: \.self) { term in
                    HStack {
                        Text(term)
                            .lineLimit(1)
                            .help(term)
                        Spacer()
                        Button(action: { titleFilterTerms.removeAll { $0 == term } }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack {
                    TextField("Part of a title", text: $newTitleTerm)
                        .textFieldStyle(.roundedBorder)
                        .disableAutocorrection(true)
                    Button("Add") {
                        addTitleTerm()
                    }
                    .disabled(newTitleTerm.isEmpty)
                }
            }

            Picker("Filter mode", selection: $filterMode) {
                Text("Blocklist").tag(FilterMode.blocklist)
                Text("Allowlist").tag(FilterMode.allowlist)
            }
            .pickerStyle(.segmented)

            Section {
                Defaults.Toggle(
                    "Group the source list by application", key: .groupSourcesByApplication)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Actions

    private func addAppFilter() {
        guard !newAppName.isEmpty else { return }
        logger.info("Adding app filter: '\(newAppName)'")
        appFilterNames.append(newAppName)
        newAppName = ""
    }

    private func addTitleTerm() {
        guard !newTitleTerm.isEmpty, !titleFilterTerms.contains(newTitleTerm) else { return }
        titleFilterTerms.append(newTitleTerm)
        newTitleTerm = ""
    }

    private func removeAppFilter(_ appName: String) {
        if let index = appFilterNames.firstIndex(of: appName) {
            appFilterNames.remove(at: index)
            logger.info("Removed app filter: '\(appName)'")
        }
    }
}

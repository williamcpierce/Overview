/*
 Shortcut/Settings/ShortcutSettingsTab.swift
 Overview

 Created by William Pierce on 1/6/25.
*/

import KeyboardShortcuts
import ScreenCaptureKit
import SwiftUI

struct ShortcutSettingsTab: View {
    // Dependencies
    /// Observed itself: changes inside it do not reach the manager's observers.
    @ObservedObject private var storage: ShortcutStorage
    @ObservedObject private var sourceManager: SourceManager
    private let logger = AppLogger.settings

    // Private State
    @State private var showingShortcutInfo: Bool = false
    @State private var showingWindowTitlesInfo: Bool = false
    @State private var showingDeleteAlert: Bool = false
    @State private var newWindowTitles: String = ""
    @State private var shortcutToDelete: Shortcut?
    @State private var shortcutForList: Shortcut?

    // Title Editor State
    @State private var isWindowTitlesEditorVisible: Bool = false
    @State private var shortcutToEdit: Shortcut?
    @State private var titlesJSON: String = ""
    @State private var jsonError: String? = nil

    @State private var availableSources: [SCWindow] = []

    @State private var selectedQuickAddSource: SCWindow? = nil

    init(shortcutManager: ShortcutManager, sourceManager: SourceManager) {
        self.storage = shortcutManager.shortcutStorage
        self.sourceManager = sourceManager
    }

    var body: some View {
        Form {
            Section {
                Text("Preview Shortcuts")
                    .font(.headline)
                    .padding(.bottom, 4)

                HStack {
                    Text("Next previewed application")
                    Spacer()
                    KeyboardShortcuts.Recorder("", name: .cyclePreviewsForward)
                }

                HStack {
                    Text("Previous previewed application")
                    Spacer()
                    KeyboardShortcuts.Recorder("", name: .cyclePreviewsBackward)
                }

                HStack {
                    Text("Hold to edit previews")
                    Spacer()
                    KeyboardShortcuts.Recorder("", name: .holdToEditPreviews)
                }
            }

            Section {
                HStack {
                    Text("Window Activation")
                        .font(.headline)
                    Spacer()
                    InfoPopover(
                        content: .shortcutActivation,
                        isPresented: $showingShortcutInfo
                    )
                }
                .padding(.bottom, 4)

                VStack {
                    if storage.shortcuts.isEmpty {
                        List {
                            Text("No shortcuts configured")
                                .foregroundColor(.secondary)
                        }
                    } else {
                        List(storage.shortcuts) { shortcut in
                            HStack {
                                Button(action: { shortcutForList = shortcut }) {
                                    Image(systemName: "pencil")
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Edit window titles")

                                Button(action: {
                                    shortcutToEdit = shortcut
                                    prepareTitlesEditor(for: shortcut)
                                }) {
                                    Image(systemName: "ellipsis.curlybraces")
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Edit window titles as JSON")

                                VStack(alignment: .leading) {
                                    ForEach(
                                        Array(shortcut.windowTitles.prefix(2)).indices, id: \.self
                                    ) { index in
                                        Text(shortcut.windowTitles[index])
                                            .lineLimit(1)
                                            .help(shortcut.windowTitles[index])
                                    }

                                    if shortcut.windowTitles.count > 2 {
                                        Text(
                                            "+\(shortcut.windowTitles.count - 2) more"
                                        )
                                        .foregroundColor(.secondary)
                                        .font(.caption)
                                    }
                                }

                                Spacer()

                                KeyboardShortcuts.Recorder("", name: shortcut.shortcutName)
                                    .frame(width: 120)

                                Toggle(
                                    "",
                                    isOn: Binding(
                                        get: { shortcut.isEnabled },
                                        set: {
                                            storage.updateShortcut(id: shortcut.id, isEnabled: $0)
                                        })
                                )
                                .toggleStyle(.switch)
                                .scaleEffect(0.7)
                                .labelsHidden()
                                .padding(.leading, 8)

                                Button(action: {
                                    shortcutToDelete = shortcut
                                    showingDeleteAlert = true
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                                .padding(.horizontal, -8)
                            }
                        }
                    }
                }
                .sheet(item: $shortcutForList) { shortcut in
                    ShortcutTitlesEditor(
                        titles: shortcut.windowTitles, sources: availableSources
                    ) { titles in
                        storage.updateShortcut(
                            id: shortcut.id, windowTitles: titles)
                    }
                }

                VStack {
                    HStack {
                        Text("Window Title(s)")
                        Spacer()
                        SourceListView(
                            selectedSource: $selectedQuickAddSource,
                            sources: availableSources,
                            onSourceSelected: { source in
                                if let source = source {
                                    appendWindowTitle(source.title ?? "")
                                    selectedQuickAddSource = nil
                                }
                            },
                            previewText: "Add open window"
                        )
                        InfoPopover(
                            content: .shortcutWindowTitles,
                            isPresented: $showingWindowTitlesInfo
                        )
                        Button("Add") {
                            addShortcut()
                        }
                        .disabled(newWindowTitles.isEmpty)
                    }

                    TextEditor(text: $newWindowTitles)
                        .font(.system(.body, design: .default))
                        .disableAutocorrection(true)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 60)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                        )
                }
            }
        }
        .formStyle(.grouped)
        .task { refreshSourceList() }
        .alert("Delete Shortcut", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                if let shortcut = shortcutToDelete {
                    storage.deleteShortcut(id: shortcut.id)
                }
                shortcutToDelete = nil
            }
        } message: {
            if let shortcut = shortcutToDelete {
                let titles = shortcut.windowTitles.joined(separator: ", ")
                Text("Delete shortcut for '\(titles)'? This cannot be undone.")
            } else {
                Text("Select a shortcut to delete")
            }
        }
        .sheet(isPresented: $isWindowTitlesEditorVisible) {
            JSONEditorSheet(
                text: $titlesJSON, error: jsonError,
                onCancel: {
                    isWindowTitlesEditorVisible = false
                    jsonError = nil
                },
                onSave: { applyTitlesJSON(titlesJSON) })
        }
    }

    // MARK: - Actions

    private func addShortcut() {
        let titles = ShortcutTitles.list(fromCommaSeparated: newWindowTitles)
        guard !titles.isEmpty else { return }

        _ = storage.createShortcut(windowTitles: titles)
        newWindowTitles = ""
    }

    // MARK: - Window Titles JSON Editor

    private func prepareTitlesEditor(for shortcut: Shortcut) {
        titlesJSON = ShortcutTitles.json(for: shortcut.windowTitles)
        isWindowTitlesEditorVisible = true
    }

    private func applyTitlesJSON(_ text: String) {
        guard let shortcut = shortcutToEdit else { return }

        do {
            let titles = try ShortcutTitles.list(fromJSON: text)
            storage.updateShortcut(id: shortcut.id, windowTitles: titles)
            jsonError = nil
            isWindowTitlesEditorVisible = false
        } catch {
            jsonError = error.localizedDescription
        }
    }

    // MARK: - Window Selection Helpers

    private func refreshSourceList() {
        Task { await updateAvailableSources() }
    }

    private func updateAvailableSources() async {
        do {
            availableSources = try await sourceManager.getFilteredSources()
        } catch {
            logger.logError(error, context: "Failed to retrieve source windows")
        }
    }

    private func appendWindowTitle(_ title: String) {
        newWindowTitles += newWindowTitles.isEmpty ? title : ", \(title)"
    }
}

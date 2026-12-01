/*
 Shortcut/Settings/ShortcutSettingsTab.swift
 Overview
*/

import KeyboardShortcuts
import ScreenCaptureKit
import SwiftUI

struct ShortcutSettingsTab: View {
    // Dependencies
    /// Observed itself: changes inside it do not reach the manager's observers.
    @ObservedObject private var storage: ShortcutStorage
    /// Only asked for the open windows, so not observed.
    private let sourceManager: SourceManager
    private let logger = AppLogger.settings

    /// The sheets a window shortcut can open. One `sheet` modifier shows them
    /// all, since two on one view do not both work on every macOS version.
    private enum EditorSheet: Identifiable {
        case titles(Shortcut)
        case json(Shortcut)
        case allJSON

        var id: String {
            switch self {
            case .titles(let shortcut): return "titles-\(shortcut.id)"
            case .json(let shortcut): return "json-\(shortcut.id)"
            case .allJSON: return "all-json"
            }
        }
    }

    // Private State
    @State private var showingDeleteAlert: Bool = false
    @State private var newWindowTitles: String = ""
    @State private var shortcutToDelete: Shortcut?
    @State private var editorSheet: EditorSheet?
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
                SettingsSectionHeader(title: "Preview Shortcuts", info: .previewShortcuts)

                recorder("Hide all previews", name: .toggleHideAllPreviews)
                recorder("Next previewed application", name: .cyclePreviewsForward)
                recorder("Previous previewed application", name: .cyclePreviewsBackward)
                recorder("Hold to edit previews", name: .holdToEditPreviews)
            }

            Section {
                SettingsSectionHeader(title: "Window Shortcuts", info: .windowShortcuts) {
                    Button(action: prepareAllShortcutsEditor) {
                        Image(systemName: "ellipsis.curlybraces")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit as JSON")
                    .help("Edit window shortcuts as JSON")
                }

                if storage.shortcuts.isEmpty {
                    SettingsList.EmptyRow(text: "No window shortcuts")
                }
                ForEach(storage.shortcuts) { shortcut in
                    row(for: shortcut)
                }

                SettingsList.AddRow(
                    placeholder: "Window titles, separated by commas", text: $newWindowTitles,
                    canAdd: !newTitles.isEmpty, add: addShortcut)

                LabeledContent("Add an open window's title") {
                    SourceListView(
                        selectedSource: $selectedQuickAddSource,
                        sources: availableSources,
                        onSourceSelected: { source in
                            if let source = source {
                                appendWindowTitle(source.title ?? "")
                                selectedQuickAddSource = nil
                            }
                        },
                        previewText: "Choose…"
                    )
                    .labelsHidden()
                    .fixedSize()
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
                Text("Delete the shortcut for '\(titles)'? This cannot be undone.")
            } else {
                Text("Select a shortcut to delete")
            }
        }
        .sheet(item: $editorSheet) { sheet in
            switch sheet {
            case .titles(let shortcut):
                ShortcutTitlesEditor(titles: shortcut.windowTitles, sources: availableSources) {
                    titles in
                    storage.updateShortcut(id: shortcut.id, windowTitles: titles)
                }
            case .json(let shortcut):
                JSONEditorSheet(
                    title: "Window Titles as JSON",
                    message: "A list of titles, in the order the shortcut switches to them.",
                    text: $titlesJSON, error: jsonError,
                    onCancel: {
                        editorSheet = nil
                        jsonError = nil
                    },
                    onSave: { applyTitlesJSON(titlesJSON, to: shortcut) })
            case .allJSON:
                JSONEditorSheet(
                    title: "Window Shortcuts as JSON",
                    message:
                        "Saving replaces every window shortcut with those in this text. A shortcut keeps its keys while its id is kept; one without an id is new, and its keys are set in the list.",
                    text: $titlesJSON, error: jsonError, minimumHeight: 300,
                    onCancel: {
                        editorSheet = nil
                        jsonError = nil
                    },
                    onSave: { applyAllShortcutsJSON(titlesJSON) })
            }
        }
    }

    /// A plain row rather than the recorder's own label: in a grouped form, that
    /// label sets the recorder lower than the text beside it.
    private func recorder(_ label: String, name: KeyboardShortcuts.Name) -> some View {
        HStack {
            Text(label)
            Spacer()
            KeyboardShortcuts.Recorder(for: name)
        }
    }

    private func row(for shortcut: Shortcut) -> some View {
        HStack {
            VStack(alignment: .leading) {
                ForEach(Array(shortcut.windowTitles.prefix(2)).indices, id: \.self) { index in
                    Text(shortcut.windowTitles[index])
                        .lineLimit(1)
                        .help(shortcut.windowTitles[index])
                }

                if shortcut.windowTitles.count > 2 {
                    Text("+\(shortcut.windowTitles.count - 2) more")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            KeyboardShortcuts.Recorder(for: shortcut.shortcutName)
                .frame(width: 120)
                .padding(.trailing, 8)

            SettingsList.EnabledSwitch(
                help: "Turn this shortcut on or off",
                isOn: Binding(
                    get: { shortcut.isEnabled },
                    set: { storage.updateShortcut(id: shortcut.id, isEnabled: $0) })
            )

            SettingsList.ActionsMenu {
                Button("Edit Window Titles…") { editorSheet = .titles(shortcut) }
                Button("Edit as JSON…") { prepareTitlesEditor(for: shortcut) }
                Divider()
                Button("Delete…") {
                    shortcutToDelete = shortcut
                    showingDeleteAlert = true
                }
            }
        }
    }

    // MARK: - Actions

    private var newTitles: [String] {
        ShortcutTitles.list(fromCommaSeparated: newWindowTitles)
    }

    private func addShortcut() {
        let titles = newTitles
        guard !titles.isEmpty else { return }

        _ = storage.createShortcut(windowTitles: titles)
        newWindowTitles = ""
    }

    // MARK: - Window Titles JSON Editor

    private func prepareTitlesEditor(for shortcut: Shortcut) {
        titlesJSON = ShortcutTitles.json(for: shortcut.windowTitles)
        jsonError = nil
        editorSheet = .json(shortcut)
    }

    private func applyTitlesJSON(_ text: String, to shortcut: Shortcut) {
        do {
            let titles = try ShortcutTitles.list(fromJSON: text)
            storage.updateShortcut(id: shortcut.id, windowTitles: titles)
            jsonError = nil
            editorSheet = nil
        } catch {
            jsonError = error.localizedDescription
        }
    }

    private func prepareAllShortcutsEditor() {
        titlesJSON = storage.exportJSON()
        jsonError = nil
        editorSheet = .allJSON
    }

    private func applyAllShortcutsJSON(_ text: String) {
        jsonError = storage.importJSON(text)
        if jsonError == nil {
            editorSheet = nil
        }
    }

    // MARK: - Window Selection Helpers

    private func refreshSourceList() {
        Task { await updateAvailableSources() }
    }

    private func updateAvailableSources() async {
        do {
            availableSources = try await sourceManager.filteredSources()
        } catch {
            logger.logError(error, context: "Failed to retrieve source windows")
        }
    }

    private func appendWindowTitle(_ title: String) {
        newWindowTitles += newWindowTitles.isEmpty ? title : ", \(title)"
    }
}

/*
 Layout/Settings/LayoutSettingsTab.swift
 Overview

 The Layouts settings tab.
*/

import Defaults
import SwiftUI

struct LayoutSettingsTab: View {
    // Dependencies
    @ObservedObject private var layoutManager: LayoutManager
    @ObservedObject private var windowManager: WindowManager
    private let logger = AppLogger.settings

    // Private State
    @State private var showingApplyAlert: Bool = false
    @State private var showingUpdateAlert: Bool = false
    @State private var showingDeleteAlert: Bool = false
    @State private var layoutToModify: Layout? = nil
    @State private var newLayoutName: String = ""

    // JSON Editor State
    @State private var jsonTarget: JSONTarget? = nil
    @State private var layoutsJSON: String = ""
    @State private var jsonError: String? = nil

    // Layout Settings
    @Default(.launchLayoutUUID) private var launchLayoutUUID

    /// What the JSON editor shows. The sheet is given it, rather than reading
    /// state of its own: `sheet(isPresented:)` kept the choice made before.
    private enum JSONTarget: Identifiable {
        case all
        case layout(Layout)

        var id: String {
            switch self {
            case .all: return "all"
            case .layout(let layout): return layout.id.uuidString
            }
        }
    }

    init(windowManager: WindowManager, layoutManager: LayoutManager) {
        self.layoutManager = layoutManager
        self.windowManager = windowManager
    }

    var body: some View {
        Form {
            Section {
                SettingsSectionHeader(title: "Layouts", info: .windowLayouts) {
                    Button(action: { prepareJSONEditor(for: nil) }) {
                        Image(systemName: "ellipsis.curlybraces")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit as JSON")
                    .help("Edit layouts as JSON")
                }

                if layoutManager.layouts.isEmpty {
                    SettingsList.EmptyRow(text: "No layouts")
                }
                ForEach(layoutManager.layouts) { layout in
                    row(for: layout)
                }

                SettingsList.AddRow(
                    placeholder: "New layout name", buttonTitle: "Save Layout",
                    note: "Saves the previews that are open now as a new layout.",
                    text: $newLayoutName, canAdd: canCreateLayout, add: createLayout)
            }

            Section {
                SettingsSectionHeader(title: "Applying Layouts", info: .layoutOptions)

                Picker("Apply on launch", selection: $launchLayoutUUID) {
                    Text("None").tag(nil as UUID?)
                    ForEach(layoutManager.layouts) { layout in
                        Text(layout.name).tag(layout.id as UUID?)
                    }
                }

                Defaults.Toggle("Close open previews first", key: .closeWindowsOnApply)
            }
        }
        .formStyle(.grouped)
        .alert("Apply Layout", isPresented: $showingApplyAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Apply") {
                if let layout = layoutToModify {
                    windowManager.applyLayout(layout)
                }
                layoutToModify = nil
            }
        } message: {
            if let layout = layoutToModify {
                Group {
                    if Defaults[.closeWindowsOnApply] {
                        Text("Apply layout '\(layout.name)'? The open previews will close first.")
                    } else {
                        Text("Apply layout '\(layout.name)'?")
                    }
                }
            } else {
                Text("Select a layout to apply")
            }
        }
        .alert("Replace Layout", isPresented: $showingUpdateAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Replace") {
                if let layout = layoutToModify {
                    layoutManager.updateLayout(id: layout.id)
                }
                layoutToModify = nil
            }
        } message: {
            if let layout = layoutToModify {
                Text("Replace layout '\(layout.name)' with the previews that are open now?")
            } else {
                Text("Select a layout to replace")
            }
        }
        .alert("Delete Layout", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                if let layout = layoutToModify {
                    layoutManager.deleteLayout(id: layout.id)
                    if launchLayoutUUID == layout.id {
                        launchLayoutUUID = nil
                    }
                }
                layoutToModify = nil
            }
        } message: {
            if let layout = layoutToModify {
                Text("Delete layout '\(layout.name)'? This cannot be undone.")
            } else {
                Text("Select a layout to delete")
            }
        }
        .sheet(item: $jsonTarget) { target in
            JSONEditorSheet(
                title: Self.jsonTitle(for: target),
                message: Self.jsonMessage(for: target),
                text: $layoutsJSON, error: jsonError, width: 600, minimumHeight: 300,
                onCancel: {
                    jsonTarget = nil
                    jsonError = nil
                },
                onSave: { applyJSON(layoutsJSON, to: target) })
        }
    }

    private func row(for layout: Layout) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(layout.name)
                    .lineLimit(1)
                    .help(layout.name)
                Text(Self.summary(of: layout))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button("Apply") {
                layoutToModify = layout
                showingApplyAlert = true
            }
            .controlSize(.small)
            .help("Open this layout's previews")

            SettingsList.ActionsMenu {
                Toggle(
                    "Open Previews When Their Windows Appear",
                    isOn: Binding(
                        get: { layout.opensWithWindows },
                        set: { layoutManager.setOpensWithWindows(id: layout.id, $0) })
                )
                Divider()
                Button("Edit as JSON…") { prepareJSONEditor(for: layout) }
                Button("Replace with Open Previews…") {
                    layoutToModify = layout
                    showingUpdateAlert = true
                }
                Button("Delete…") {
                    layoutToModify = layout
                    showingDeleteAlert = true
                }
            }
        }
    }

    private var trimmedLayoutName: String {
        newLayoutName.trimmingCharacters(in: .whitespaces)
    }

    private var canCreateLayout: Bool {
        !trimmedLayoutName.isEmpty && layoutManager.isLayoutNameUnique(trimmedLayoutName)
    }

    /// How many windows a layout has, and whether it opens with them.
    static func summary(of layout: Layout) -> String {
        let count = "\(layout.windows.count) \(layout.windows.count == 1 ? "window" : "windows")"
        return layout.opensWithWindows ? "\(count) · opens with its windows" : count
    }

    // MARK: - Actions

    private static func jsonTitle(for target: JSONTarget) -> String {
        switch target {
        case .all: return "Layouts as JSON"
        case .layout(let layout): return "Layout '\(layout.name)' as JSON"
        }
    }

    private static func jsonMessage(for target: JSONTarget) -> String {
        switch target {
        case .all: return "Saving replaces every layout with the layouts in this text."
        case .layout: return "Saving replaces this layout with the one in this text."
        }
    }

    private func prepareJSONEditor(for layout: Layout?) {
        if let layout {
            guard let text = layoutManager.exportJSON(id: layout.id) else { return }
            layoutsJSON = text
        } else {
            layoutsJSON = layoutManager.exportJSON()
        }
        jsonError = nil
        jsonTarget = layout.map(JSONTarget.layout) ?? .all
    }

    private func createLayout() {
        guard canCreateLayout, layoutManager.createLayout(name: trimmedLayoutName) != nil
        else {
            logger.warning("Attempted to create layout with empty or non-unique name")
            return
        }
        newLayoutName = ""
    }

    private func applyJSON(_ text: String, to target: JSONTarget) {
        switch target {
        case .all: jsonError = layoutManager.importJSON(text)
        case .layout(let layout): jsonError = layoutManager.importJSON(text, into: layout.id)
        }
        if jsonError == nil {
            jsonTarget = nil
        }
    }
}

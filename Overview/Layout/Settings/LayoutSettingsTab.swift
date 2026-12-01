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
    @State private var isJSONEditorVisible: Bool = false
    @State private var layoutsJSON: String = ""
    @State private var jsonError: String? = nil

    // Layout Settings
    @Default(.launchLayoutUUID) private var launchLayoutUUID

    init(windowManager: WindowManager, layoutManager: LayoutManager) {
        self.layoutManager = layoutManager
        self.windowManager = windowManager
    }

    var body: some View {
        Form {
            Section {
                SettingsSectionHeader(title: "Layouts", info: .windowLayouts) {
                    Button(action: prepareJSONEditor) {
                        Image(systemName: "ellipsis.curlybraces")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Edit layouts as JSON")
                }

                VStack {
                    List {
                        if layoutManager.layouts.isEmpty {
                            Text("No layouts saved")
                                .foregroundColor(.secondary)
                        } else {
                            ForEach(layoutManager.layouts) { layout in
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(layout.name)
                                            .lineLimit(1)
                                        Text(Self.summary(of: layout))
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Button {
                                        layoutToModify = layout
                                        showingApplyAlert = true
                                    } label: {
                                        Image(systemName: CompatibleSymbol.applyLayout.name)
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Apply layout")

                                    Button {
                                        layoutToModify = layout
                                        showingUpdateAlert = true
                                    } label: {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Update layout with the open previews")

                                    Button {
                                        layoutToModify = layout
                                        showingDeleteAlert = true
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Delete layout")

                                    Toggle(
                                        "Open with windows",
                                        isOn: Binding(
                                            get: { layout.opensWithWindows },
                                            set: {
                                                layoutManager.setOpensWithWindows(
                                                    id: layout.id, $0)
                                            })
                                    )
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .controlSize(.mini)
                                    .help("Open each preview whenever its window appears")
                                }
                            }
                        }
                    }
                }

                HStack {
                    TextField("Layout name", text: $newLayoutName)
                        .textFieldStyle(.roundedBorder)

                    Button("Create") {
                        createLayout()
                    }
                    .disabled(
                        newLayoutName.isEmpty || !layoutManager.isLayoutNameUnique(newLayoutName))
                }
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
        .alert("Update Layout", isPresented: $showingUpdateAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Update") {
                if let layout = layoutToModify {
                    layoutManager.updateLayout(id: layout.id)
                }
                layoutToModify = nil
            }
        } message: {
            if let layout = layoutToModify {
                Text("Replace layout '\(layout.name)' with the previews that are open now?")
            } else {
                Text("Select a layout to update")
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
        .sheet(isPresented: $isJSONEditorVisible) {
            JSONEditorSheet(
                text: $layoutsJSON, error: jsonError, width: 600, minimumHeight: 300,
                onCancel: {
                    isJSONEditorVisible = false
                    jsonError = nil
                },
                onSave: { applyJSON(layoutsJSON) })
        }
    }

    /// How many windows a layout has, and whether it opens with them.
    static func summary(of layout: Layout) -> String {
        let count = "\(layout.windows.count) \(layout.windows.count == 1 ? "window" : "windows")"
        return layout.opensWithWindows ? "\(count) · opens with its windows" : count
    }

    // MARK: - Actions

    private func prepareJSONEditor() {
        layoutsJSON = layoutManager.exportJSON()
        jsonError = nil
        isJSONEditorVisible = true
    }

    private func createLayout() {
        guard !newLayoutName.isEmpty, layoutManager.createLayout(name: newLayoutName) != nil
        else {
            logger.warning("Attempted to create layout with empty or non-unique name")
            return
        }
        newLayoutName = ""
    }

    private func applyJSON(_ text: String) {
        jsonError = layoutManager.importJSON(text)
        if jsonError == nil {
            isJSONEditorVisible = false
        }
    }
}

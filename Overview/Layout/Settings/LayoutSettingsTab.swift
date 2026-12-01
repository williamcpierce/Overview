/*
 Layout/Settings/LayoutSettingsTab.swift
 Overview

 Created by William Pierce on 2/24/25.

 Provides a user interface for creating, managing, and applying window layouts.
*/

import Defaults
import SwiftUI

struct LayoutSettingsTab: View {
    // Dependencies
    @ObservedObject private var layoutManager: LayoutManager
    @ObservedObject private var windowManager: WindowManager
    private let logger = AppLogger.settings

    // Private State
    @State private var showingLayoutInfo: Bool = false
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
                HStack {
                    Text("Window Layouts")
                        .font(.headline)

                    Spacer()

                    Button(action: {
                        prepareJSONEditor()
                    }) {
                        Image(systemName: "ellipsis.curlybraces")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Edit layouts as JSON")

                    InfoPopover(
                        content: .windowLayouts,
                        isPresented: $showingLayoutInfo
                    )
                }
                .padding(.bottom, 4)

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
                                        Text(
                                            "\(layout.windows.count) \(layout.windows.count == 1 ? "window" : "windows")"
                                        )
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
                                    .help("Update layout")

                                    Button {
                                        layoutToModify = layout
                                        showingDeleteAlert = true
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Delete layout")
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

            VStack {
                HStack {
                    Text("Apply layout on launch")
                    Spacer()
                    Picker("", selection: $launchLayoutUUID) {
                        Text("None").tag(nil as UUID?)
                        ForEach(layoutManager.layouts) { layout in
                            Text(layout.name).tag(layout.id as UUID?)
                        }
                    }
                    .frame(width: 160)
                }

                Defaults.Toggle(
                    "Close all windows when applying layouts", key: .closeWindowsOnApply)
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
                        Text("Apply layout '\(layout.name)'? This will close all current windows.")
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
                Text("Update layout '\(layout.name)' with current window layout?")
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

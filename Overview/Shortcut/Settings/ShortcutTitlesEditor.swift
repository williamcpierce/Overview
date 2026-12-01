/*
 Shortcut/Settings/ShortcutTitlesEditor.swift
 Overview

 A sheet for adding, removing, renaming and reordering a shortcut's window titles.
*/

import ScreenCaptureKit
import SwiftUI

struct ShortcutTitlesEditor: View {
    let sources: [SCWindow]
    let onSave: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var list: TitleList
    @State private var sourceToAdd: SCWindow?

    init(titles: [String], sources: [SCWindow], onSave: @escaping ([String]) -> Void) {
        self.sources = sources
        self.onSave = onSave
        _list = State(initialValue: TitleList(titles))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Window Titles")
                .font(.headline)
            Text("The shortcut moves through these in order.")
                .foregroundColor(.secondary)

            ScrollView {
                VStack {
                    ForEach($list.entries) { $entry in
                        row($entry)
                    }
                }
            }
            .frame(height: 200)

            HStack {
                Button("Add Title") { list.add() }
                SourceListView(
                    selectedSource: $sourceToAdd,
                    sources: sources,
                    onSourceSelected: { source in
                        if let title = source?.title {
                            list.add(title)
                            sourceToAdd = nil
                        }
                    },
                    previewText: "Add open window"
                )
            }

            Divider()

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    onSave(list.titles)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!list.canSave)
            }
        }
        .padding()
        .frame(width: 400)
    }

    private func row(_ entry: Binding<TitleList.Entry>) -> some View {
        let id = entry.wrappedValue.id

        return HStack {
            TextField("Window title", text: entry.title)
                .textFieldStyle(.roundedBorder)
                .disableAutocorrection(true)
                .labelsHidden()
            Button(action: { list.move(id, by: -1) }) {
                Image(systemName: "chevron.up")
            }
            .help("Move earlier")
            .disabled(list.entries.first?.id == id)
            Button(action: { list.move(id, by: 1) }) {
                Image(systemName: "chevron.down")
            }
            .help("Move later")
            .disabled(list.entries.last?.id == id)
            Button(action: { list.remove(id) }) {
                Image(systemName: "xmark.circle.fill")
            }
            .help("Remove")
        }
        .buttonStyle(.borderless)
    }
}

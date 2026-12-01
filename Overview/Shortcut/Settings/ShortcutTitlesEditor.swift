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

    /// Room around the fields for their focus rings, which are drawn outside the
    /// field and were cut off by the edges of the scroll view.
    private static let focusRingInset: CGFloat = 4

    init(titles: [String], sources: [SCWindow], onSave: @escaping ([String]) -> Void) {
        self.sources = sources
        self.onSave = onSave
        _list = State(initialValue: TitleList(titles))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Window Titles")
                    .font(.headline)
                Text("Each press of the shortcut switches to the next of these, in order.")
                    .foregroundColor(.secondary)
            }

            ScrollView {
                VStack(spacing: 8) {
                    if list.entries.isEmpty {
                        SettingsList.EmptyRow(text: "No titles")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach($list.entries) { $entry in
                        row($entry)
                    }
                }
                .padding(Self.focusRingInset)
            }
            // Lines the fields up with the text above, outside the inset.
            .padding(.horizontal, -Self.focusRingInset)
            .frame(height: 200)

            HStack {
                // Fixed, or the source menu beside it takes all the width and
                // leaves the button without its label.
                Button("Add Title") { list.add() }
                    .fixedSize()
                SourceListView(
                    selectedSource: $sourceToAdd,
                    sources: sources,
                    onSourceSelected: { source in
                        if let title = source?.title {
                            list.add(title)
                            sourceToAdd = nil
                        }
                    },
                    previewText: "Add an Open Window's Title"
                )
                .labelsHidden()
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
        .frame(width: 420)
    }

    private func row(_ entry: Binding<TitleList.Entry>) -> some View {
        let id = entry.wrappedValue.id

        return HStack(spacing: 8) {
            TextField("Window title", text: entry.title, prompt: Text("Window title"))
                .textFieldStyle(.roundedBorder)
                .disableAutocorrection(true)
                .labelsHidden()
            Group {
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
            }
            .buttonStyle(.borderless)
            SettingsList.RemoveButton { list.remove(id) }
        }
    }
}

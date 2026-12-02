/*
 Settings/Components/SettingsList.swift
 Overview

 The parts the lists in Settings are built from, so that layouts, window
 shortcuts and source filters look and work alike: one row per entry in the
 section itself, its controls at the end of the row, and a field to add an
 entry at the bottom.
*/

import SwiftUI

enum SettingsList {
    /// Shown in place of the entries when there are none.
    struct EmptyRow: View {
        let text: String

        var body: some View {
            Text(text)
                .foregroundColor(.secondary)
        }
    }

    /// A small icon that acts on its row. It responds across a square the
    /// size of a control, not only on the icon's own pixels.
    struct IconButton: View {
        let systemName: String
        let help: String
        let action: () -> Void

        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            Button(action: action) {
                Image(systemName: systemName)
                    .foregroundColor(.secondary)
                    .opacity(isEnabled ? 1 : 0.4)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(help)
            .accessibilityLabel(help)
        }
    }

    /// Removes an entry straight away, for lists of plain text that are quick
    /// to add again.
    struct RemoveButton: View {
        let action: () -> Void

        var body: some View {
            IconButton(systemName: "xmark.circle.fill", help: "Remove", action: action)
        }
    }

    /// Turns an entry on or off without deleting it.
    struct EnabledSwitch: View {
        let help: String
        @Binding var isOn: Bool

        var body: some View {
            Toggle(help, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .help(help)
        }
    }

    /// An entry's other actions, named in a menu rather than shown as a row of
    /// icons whose meaning has to be guessed.
    struct ActionsMenu<Content: View>: View {
        @ViewBuilder let content: Content

        var body: some View {
            Menu {
                content
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More actions")
        }
    }

    /// A field and a button to add what it holds, at the bottom of a list, with
    /// a note below where what is added needs saying. Return adds too.
    struct AddRow: View {
        let placeholder: String
        var buttonTitle: String = "Add"
        var note: String? = nil
        @Binding var text: String
        let canAdd: Bool
        let add: () -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    TextField(placeholder, text: $text, prompt: Text(placeholder))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .disableAutocorrection(true)
                        .onSubmit { if canAdd { add() } }
                    Button(buttonTitle, action: add)
                        .disabled(!canAdd)
                }
                if let note {
                    Text(note)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}

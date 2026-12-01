/*
 Settings/Components/JSONEditorSheet.swift
 Overview

 The sheet for editing layouts and shortcut titles as JSON.
*/

import SwiftUI

struct JSONEditorSheet: View {
    let title: String
    /// What saving does, so it is clear before Save is clicked.
    let message: String
    @Binding var text: String
    let error: String?
    var minimumHeight: CGFloat = 200
    let onCancel: () -> Void
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(message)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, 12)

            if let error {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(error)
                }
                .foregroundColor(.red)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.red.opacity(0.1))
            }

            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .disableAutocorrection(true)
                .scrollContentBackground(.hidden)
                .frame(maxWidth: .infinity, minHeight: minimumHeight, maxHeight: .infinity)
        }
        .padding()
        .safeAreaInset(edge: .bottom) {
            VStack {
                Divider()
                HStack(spacing: 12) {
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .keyboardShortcut(.cancelAction)
                    Button("Save", action: onSave)
                        .keyboardShortcut(.defaultAction)
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .background(.ultraThinMaterial)
        }
        .background(.ultraThickMaterial)
        // A sheet wider than the settings window is cut off at both sides.
        .frame(width: 420)
    }
}

extension String {
    /// Text fields like to substitute curly quotes, which JSON does not accept.
    var withStraightQuotes: String {
        replacingOccurrences(of: "\u{201C}", with: "\"")
            .replacingOccurrences(of: "\u{201D}", with: "\"")
    }
}

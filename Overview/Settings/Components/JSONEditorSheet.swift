/*
 Settings/Components/JSONEditorSheet.swift
 Overview

 The sheet for editing layouts and shortcut titles as JSON.
*/

import SwiftUI

struct JSONEditorSheet: View {
    @Binding var text: String
    let error: String?
    var width: CGFloat = 500
    var minimumHeight: CGFloat = 200
    let onCancel: () -> Void
    let onSave: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let error {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(error)
                }
                .foregroundColor(.red)
                .padding()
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
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .background(.ultraThinMaterial)
        }
        .background(.ultraThickMaterial)
        .frame(width: width)
    }
}

extension String {
    /// Text fields like to substitute curly quotes, which JSON does not accept.
    var withStraightQuotes: String {
        replacingOccurrences(of: "\u{201C}", with: "\"")
            .replacingOccurrences(of: "\u{201D}", with: "\"")
    }
}

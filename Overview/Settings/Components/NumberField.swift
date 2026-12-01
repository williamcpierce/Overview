/*
 Settings/Components/NumberField.swift
 Overview

 A number entry that applies its value when editing ends. Applying a minimum on
 every keystroke turned the "3" of "300" into the minimum before "00" arrived.
*/

import SwiftUI

struct NumberField: View {
    @Binding var value: Double
    let minimum: Double

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("", text: $draft)
            .focused($isFocused)
            .onSubmit(commit)
            .onChange(of: isFocused) { focused in
                if !focused { commit() }
            }
            .onChange(of: value) { draft = Self.text(for: $0) }
            .onAppear { draft = Self.text(for: value) }
            // Closing the window or changing tabs ends editing without a focus change.
            .onDisappear(perform: commit)
    }

    private func commit() {
        if draft != Self.text(for: value) {
            value = Self.value(of: draft, minimum: minimum, otherwise: value)
        }
        draft = Self.text(for: value)
    }

    static func text(for value: Double) -> String {
        NumberFormatter().string(from: NSNumber(value: value)) ?? ""
    }

    static func value(of text: String, minimum: Double, otherwise current: Double) -> Double {
        guard let number = NumberFormatter().number(from: text)?.doubleValue else { return current }
        return max(number, minimum)
    }
}

/*
 Settings/Components/PointsField.swift
 Overview

 A number entry for a size in points, the same width wherever it is used.
*/

import SwiftUI

struct PointsField: View {
    let name: String
    @Binding var value: Double
    let minimum: Double

    var body: some View {
        NumberField(value: $value, minimum: minimum)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .frame(width: 60)
            .accessibilityLabel(name)
            .help(name)
    }
}

/// A labeled size in points. A plain row rather than `LabeledContent`, which in
/// a grouped form sets a text field lower than its label.
struct PointsRow<Fields: View>: View {
    let label: String
    @ViewBuilder let fields: Fields

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
            Spacer()
            fields
            Text("pt")
                .foregroundColor(.secondary)
        }
    }
}

extension PointsRow where Fields == PointsField {
    init(label: String, value: Binding<Double>, minimum: Double) {
        self.init(label: label) {
            PointsField(name: label, value: value, minimum: minimum)
        }
    }
}

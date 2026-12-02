/*
 Settings/Components/OpacityRow.swift
 Overview

 A labeled opacity slider with its value as a percentage. A plain row, so
 that it lays out the same inside a subsection as on a row of its own.
*/

import SwiftUI

struct OpacityRow: View {
    let label: String
    @Binding var value: Double

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
            Spacer()
            OpacitySlider(value: $value)
                .frame(width: 160)
            Text("\(Int(value * 100))%")
                .foregroundColor(.secondary)
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
    }
}

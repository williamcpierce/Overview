/*
 Settings/Components/OpacityRow.swift
 Overview

 A labeled opacity slider with its value as a percentage.
*/

import SwiftUI

struct OpacityRow: View {
    let label: String
    @Binding var value: Double

    var body: some View {
        LabeledContent(label) {
            HStack(spacing: 8) {
                OpacitySlider(value: $value)
                    .frame(width: 160)
                Text("\(Int(value * 100))%")
                    .foregroundColor(.secondary)
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }
        }
    }
}

/*
 Settings/Components/InfoPopover.swift
 Overview

 The info button and popover that explain a settings section, and the header
 every section uses.
*/

import SwiftUI

struct InfoPopoverContent {
    struct Section {
        let title: String
        let text: String
    }

    let title: String
    let sections: [Section]
}

/// The heading of a settings section: its title, an info button explaining every
/// control in it, and optionally a button of its own and a switch that turns the
/// whole section on or off.
struct SettingsSectionHeader<Accessory: View>: View {
    let title: String
    let info: InfoPopoverContent
    /// Shows a warning instead of the info symbol, for a risky choice.
    var showWarning: Bool = false
    var isOn: Binding<Bool>? = nil
    @ViewBuilder var accessory: Accessory

    @State private var showingInfo: Bool = false

    var body: some View {
        HStack {
            Text(title)
                .font(.headline)
            Spacer()
            accessory
            InfoPopover(content: info, isPresented: $showingInfo, showWarning: showWarning)
            if let isOn {
                Toggle(title, isOn: isOn)
                    .labelsHidden()
            }
        }
        .padding(.bottom, 4)
    }
}

extension SettingsSectionHeader where Accessory == EmptyView {
    init(
        title: String, info: InfoPopoverContent, showWarning: Bool = false,
        isOn: Binding<Bool>? = nil
    ) {
        self.init(title: title, info: info, showWarning: showWarning, isOn: isOn) {
            EmptyView()
        }
    }
}

struct InfoPopover: View {
    let content: InfoPopoverContent
    @Binding var isPresented: Bool
    var showWarning: Bool = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Group {
                if showWarning {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(.orange)
                        .modifier(WiggleModifier())
                        .transition(.scale)
                } else {
                    Image(systemName: "info.circle")
                        .foregroundColor(.secondary)
                        .transition(.scale)
                }
            }
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.1), value: showWarning)
        .popover(isPresented: $isPresented) {
            VStack(alignment: .leading, spacing: 12) {
                Text(content.title)
                    .font(.headline)

                ForEach(content.sections, id: \.title) { section in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(section.title)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        Text(section.text)
                            .font(.body)
                    }
                }
            }
            .padding()
            .frame(width: 320)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

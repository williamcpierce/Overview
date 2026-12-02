/*
 Settings/Components/SettingsSubsection.swift
 Overview

 A group of related settings within a section, under a small heading. The
 group is one row of the form, so dividers fall between groups and not
 between the settings in one.
*/

import SwiftUI

struct SettingsSubsection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
            content
        }
        .toggleStyle(SettingsRowToggleStyle())
    }
}

extension SettingsSubsection where Content == EmptyView {
    /// A heading alone, for rows that cannot share one row, such as the entries
    /// of a list.
    init(title: String) {
        self.init(title: title) { EmptyView() }
    }
}

/// A switch at the end of its row, as the form draws toggles that are rows of
/// their own. A toggle inside a subsection is not a row, and would otherwise
/// be drawn as a checkbox.
struct SettingsRowToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            Toggle("", isOn: configuration.$isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
    }
}

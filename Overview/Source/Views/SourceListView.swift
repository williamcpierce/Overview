/*
 Source/Views/SourceListView.swift
 Overview

 The menu of windows to preview, grouped by application if chosen.
*/

import Defaults
import ScreenCaptureKit
import SwiftUI

struct SourceListView: View {
    // Dependencies
    @Binding var selectedSource: SCWindow?
    private let logger = AppLogger.interface

    // Public Properties
    var sources: [SCWindow]
    let onSourceSelected: (SCWindow?) -> Void

    @Default(.groupSourcesByApplication) private var groupSourcesByApplication

    var previewText: String = "Select source window..."

    var body: some View {
        Picker("", selection: selection) {
            Text(previewText).tag(nil as CGWindowID?)
            sourcesListContent
        }
        .onChange(of: selectedSource) { newValue in
            handleSourceSelection(newValue)
        }
    }

    /// The picker tags its rows by window ID. Tagged by the windows themselves,
    /// SwiftUI kept every one of them alive in a reference cycle after the list closed.
    private var selection: Binding<CGWindowID?> {
        Binding(
            get: { selectedSource?.windowID },
            set: { id in
                selectedSource = id.flatMap { id in sources.first { $0.windowID == id } }
            })
    }

    // MARK: - View Components

    private var sourcesListContent: some View {
        let sections = SourceListing.sections(
            sources, groupedByApplication: groupSourcesByApplication)

        return ForEach(sections, id: \.application) { section in
            if let application = section.application {
                Section(header: Text(application)) {
                    ForEach(section.sources, id: \.windowID) { source in
                        Text(truncateTitle(source.title ?? "Untitled"))
                            .tag(Optional(source.windowID))
                    }
                }
            } else {
                ForEach(section.sources, id: \.windowID) { source in
                    Text(
                        truncateTitle(source.title ?? "Untitled")
                            + " (\(source.applicationName ?? "Unknown"))"
                    )
                    .tag(Optional(source.windowID))
                }
            }
        }
    }

    // MARK: - Private Methods

    private func handleSourceSelection(_ source: SCWindow?) {
        if let source: SCWindow = source {
            logger.info("Source selected: '\(source.title ?? "Untitled")'")
        }
        onSourceSelected(source)
    }

    private func truncateTitle(_ title: String) -> String {
        title.count > 50 ? title.prefix(50) + "..." : title
    }
}

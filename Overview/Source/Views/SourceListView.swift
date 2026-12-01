/*
 Source/Views/SourceListView.swift
 Overview

 Created by William Pierce on 1/6/25.

 Provides a filtered list of available source windows organized by application
 for the preview window selection interface.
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
        Picker("", selection: $selectedSource) {
            Text(previewText).tag(nil as SCWindow?)
            sourcesListContent
        }
        .onChange(of: selectedSource) { newValue in
            handleSourceSelection(newValue)
        }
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
                            .tag(Optional(source))
                    }
                }
            } else {
                ForEach(section.sources, id: \.windowID) { source in
                    Text(
                        truncateTitle(source.title ?? "Untitled")
                            + " (\(source.applicationName ?? "Unknown"))"
                    )
                    .tag(Optional(source))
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

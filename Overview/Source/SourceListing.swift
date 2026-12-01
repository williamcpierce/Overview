/*
 Source/SourceListing.swift
 Overview

 Arranges the windows offered by a source picker.
*/

enum SourceListing {
    struct Section<Source: FilterableWindow> {
        /// The application name, or nil for the ungrouped list.
        let application: String?
        let sources: [Source]
    }

    static func sections<Source: FilterableWindow>(
        _ sources: [Source], groupedByApplication: Bool
    ) -> [Section<Source>] {
        let byTitle = sources.sorted { ($0.title ?? "") < ($1.title ?? "") }
        guard groupedByApplication else {
            return byTitle.isEmpty ? [] : [Section(application: nil, sources: byTitle)]
        }

        let groups = Dictionary(grouping: byTitle) { $0.applicationName ?? "Unknown" }
        return groups.keys.sorted().map {
            Section(application: $0, sources: groups[$0] ?? [])
        }
    }
}

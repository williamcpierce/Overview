/*
 Source/Settings/SourceSettingsContent.swift
 Overview
*/

extension InfoPopoverContent {
    static let sourceFilter = InfoPopoverContent(
        title: "Filter",
        sections: [
            Section(
                title: "Summary",
                text:
                    "Decides which windows a preview's source list offers, using the applications and window titles below."
            ),
            Section(
                title: "Blocklist",
                text:
                    "Offers every window except those that match. This is the default, and with nothing below, every window is offered."
            ),
            Section(
                title: "Allowlist",
                text:
                    "Offers only the windows that match. With nothing below, no windows are offered at all."
            ),
            Section(
                title: "Never Offered",
                text:
                    "Overview's own windows, windows under 100 points tall, and parts of macOS such as the menu bar, the Desktop and Control Center."
            ),
        ]
    )

    static let sourceApplications = InfoPopoverContent(
        title: "Applications",
        sections: [
            Section(
                title: "Summary",
                text:
                    "Every window of these applications matches the filter. A name must be exactly as the source list shows it, including capitals, for example \"EVE Online\"."
            )
        ]
    )

    static let sourceTitles = InfoPopoverContent(
        title: "Window Titles",
        sections: [
            Section(
                title: "Summary",
                text:
                    "A window matches the filter if its title contains any of these, in capitals or not. \"notes\" matches \"Meeting Notes\", for example."
            )
        ]
    )

    static let sourceList = InfoPopoverContent(
        title: "Source List",
        sections: [
            Section(
                title: "Group by Application",
                text:
                    "Lists windows under their application's name, each group sorted by title. When off, all windows are in one list sorted by title, with the application's name after each."
            )
        ]
    )
}

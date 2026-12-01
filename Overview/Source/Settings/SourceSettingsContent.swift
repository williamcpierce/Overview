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
                    "Decides which windows a preview's source list offers. A window matches if its application is in the applications list or its title contains anything in the window titles list: either one is enough, and both lists always apply."
            ),
            Section(
                title: "Blocklist",
                text:
                    "Offers every window except those that match. The lists below are then Blocked Applications and Blocked Window Titles. This is the default, and with both lists empty, every window is offered."
            ),
            Section(
                title: "Allowlist",
                text:
                    "Offers only the windows that match. The lists below are then Allowed Applications and Allowed Window Titles. With both lists empty, no windows are offered at all."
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
                    "Every window of these applications matches the filter: blocked with Blocklist, allowed with Allowlist. A name must be exactly as the source list shows it, including capitals, for example \"EVE Online\"."
            )
        ]
    )

    static let sourceTitles = InfoPopoverContent(
        title: "Window Titles",
        sections: [
            Section(
                title: "Summary",
                text:
                    "A window of any application matches the filter if its title contains any of these, in capitals or not: blocked with Blocklist, allowed with Allowlist. \"notes\" matches \"Meeting Notes\", for example."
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

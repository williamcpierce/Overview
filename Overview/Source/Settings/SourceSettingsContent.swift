/*
 Source/Settings/SourceSettingsContent.swift
 Overview
*/

extension InfoPopoverContent {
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
            ),
            Section(
                title: "Filter",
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

    static let switching = InfoPopoverContent(
        title: "Switching to Windows",
        sections: [
            Section(
                title: "Previewed Window",
                text:
                    "Clicking a preview, or a shortcut, brings that exact window to the front, restoring it if it is minimized. When off, or for a window on another desktop, its application comes to the front with whichever window it chooses."
            ),
            Section(
                title: "Moving the Pointer",
                text:
                    "After a shortcut switches windows, moves the pointer one point across and back. Some games take the first click where the pointer was when they were last in front until the pointer moves. Overview never clicks or types in other applications."
            ),
            Section(
                title: "Minimizing Other Windows",
                text:
                    "When Overview switches to a window, by a click, a shortcut or cycling, it minimizes the other previewed windows of that application, such as the EVE Online clients you are not playing, so that they stop drawing. Switching to one restores it. Their previews say \"Minimized\" meanwhile, since a minimized window has nothing to capture. Windows that are not previewed, and full screen windows, are left as they are."
            ),
            Section(
                title: "Accessibility Permission",
                text:
                    "Needed to bring one window forward, tell which window of an application is in use, and minimize, close, make full screen or arrange source windows. Grant it in System Settings > Privacy & Security > Accessibility."
            ),
        ]
    )
}

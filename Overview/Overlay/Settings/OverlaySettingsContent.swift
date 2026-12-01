/*
 Overlay/Settings/OverlaySettingsContent.swift
 Overview
*/

extension InfoPopoverContent {
    static let windowFocus = InfoPopoverContent(
        title: "Focus Border",
        sections: [
            Section(
                title: "Summary",
                text:
                    "Draws a border around the preview of the window you are using, to show at a glance which one that is."
            ),
            Section(
                title: "Width and Color",
                text:
                    "The border's thickness, in points, and its color. The corner mark shown in edit mode uses the same color."
            ),
            Section(
                title: "Several Windows of One Application",
                text:
                    "macOS reports which application is in use, not which of its windows, so every preview of that application shows the border. Each EVE Online client is its own application, so this does not affect them."
            ),
            Section(
                title: "With Hiding",
                text:
                    "Not drawn while Settings > Windows > Hiding hides the focused window's preview, since that preview is hidden."
            ),
        ]
    )

    static let sourceTitle = InfoPopoverContent(
        title: "Title",
        sections: [
            Section(
                title: "Summary",
                text: "Shows a title on each preview."
            ),
            Section(
                title: "Show",
                text: "The window's title, its application's name, or both."
            ),
            Section(
                title: "Position and Alignment",
                text: "At the top or bottom of the preview, on the left, center or right."
            ),
            Section(
                title: "Font Size",
                text: "The size of the title text, in points."
            ),
            Section(
                title: "Background",
                text:
                    "How dark the band behind the title is. A darker band is easier to read but covers more of the preview."
            ),
        ]
    )

    static let sourceIcon = InfoPopoverContent(
        title: "Application Icon",
        sections: [
            Section(
                title: "Summary",
                text:
                    "Shows the source application's icon in a corner of the preview, on the side away from the title."
            )
        ]
    )
}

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
                    "Not drawn while Settings > Previews > Hiding hides the focused window's preview, since that preview is hidden."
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
                title: "Trimmed Prefixes",
                text:
                    "Text removed from the start of window titles, with any spaces after it. With \"EVE -\" in the list, \"EVE - Name\" is shown as \"Name\". If several match, the longest is removed. A title that is nothing but the prefix is shown whole. Application names are not changed, and the list is hidden while only they are shown."
            ),
            Section(
                title: "Position",
                text:
                    "The edge of the preview the title is on, top or bottom, and its alignment there: left, center or right."
            ),
            Section(
                title: "Style",
                text:
                    "The size of the title text, in points, and how dark the band behind it is. A darker band is easier to read but covers more of the preview."
            ),
        ]
    )

    static let audioMeter = InfoPopoverContent(
        title: "Audio Meter",
        sections: [
            Section(
                title: "Summary",
                text:
                    "Four bars in the corner of each preview that move with its application's sound, low pitches on the left. A faint bar marks each one's peak, so you can tell which client made a noise after it stops."
            ),
            Section(
                title: "Keep Showing",
                text:
                    "How long the peaks stay. Until switched to clears them when you switch to that application, and ignores sound from the one you're using. A set time counts from the last sound, whatever you switch to."
            ),
            Section(
                title: "Size, Background and Color",
                text:
                    "Size scales the whole meter, up to twice as large. Background sets how dark the box behind the bars is; 0% hides it. Color sets the bars' color."
            ),
            Section(
                title: "Whose Sound",
                text:
                    "Each preview shows its whole application's sound, not just that window's. Every EVE client is a separate application, so each gets its own meter. Overview's own sounds are ignored."
            ),
            Section(
                title: "At 0 FPS",
                text:
                    "The meter still works. Overview keeps listening without capturing the picture. With the meter off, nothing is captured."
            ),
            Section(
                title: "Privacy",
                text:
                    "Sound is only measured, never recorded or saved. No permission is needed beyond Screen Recording."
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

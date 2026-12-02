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
                    "Shows four small bars in a corner of each preview, away from the title, that rise with the sound its window's application plays, so you can see which client sounded an alert, even after it ends."
            ),
            Section(
                title: "The Bars",
                text:
                    "From left to right, low to high sounds: a rumble moves the first, a voice the middle two, a beep or alarm the last. A fainter bar marks the loudest each has been."
            ),
            Section(
                title: "Keep Showing",
                text:
                    "After a sound ends, its faint bars stay until you switch to that window's application, and sounds from the application you are using are not kept. Or they stay for the time chosen here, counted from the latest sound, whichever application you are using. Either way they fade out."
            ),
            Section(
                title: "Whose Sound",
                text:
                    "The sound of the window's whole application, not only that window. Each EVE Online client is its own application, so each preview shows its own client's sound. Overview's own sounds are left out."
            ),
            Section(
                title: "Privacy",
                text:
                    "The sound is measured as it plays, to draw the bars, and is never recorded or saved. It needs no permission beyond Screen Recording."
            ),
            Section(
                title: "At 0 FPS",
                text:
                    "Previews at 0 FPS still show the meter. Their capture stays open for the sound alone, asking for almost no picture; with the meter off, nothing is captured at all."
            ),
            Section(
                title: "Size",
                text:
                    "How large the bars are drawn: small, half as large again, or twice as large."
            ),
            Section(
                title: "Background",
                text:
                    "How dark the plate behind the bars is. A darker plate keeps them readable over a bright window; at 0% only the bars are drawn."
            ),
            Section(
                title: "Color",
                text:
                    "The color of the bars. Pick one that stands out against the windows you preview."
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

/*
 Preview/Settings/PreviewSettingsContent.swift
 Overview
*/

extension InfoPopoverContent {
    static let capture = InfoPopoverContent(
        title: "Capture",
        sections: [
            Section(
                title: "FPS",
                text:
                    "How many times a second each preview updates. Higher rates look smoother but use more power, especially with many previews. macOS sends fewer frames while a window's content is still, so the cost depends on the source: a game or a video uses the full rate."
            ),
            Section(
                title: "Choosing a Rate",
                text:
                    "• 0 FPS: no video; previews are blank, keeping their overlays: focus border, title, application icon and audio meter. Nothing is captured unless the audio meter is on, which still needs the sound\n• 1 FPS: the least work\n• 5 or 10 FPS: a good balance for most uses\n• 30 FPS and above: smooth motion, at a much higher cost"
            ),
            Section(
                title: "1 FPS While Hidden",
                text:
                    "Previews hidden by Settings > Previews > Hiding, or by Hide All Previews, keep updating once a second, so they are nearly current when they reappear, for much less work."
            ),
            Section(
                title: "1 FPS While Focused",
                text:
                    "The preview of the window you are using updates once a second, since the window itself is in front of you. With several clients of a game such as EVE Online, the one you are playing is then not captured at full rate as well. Its preview returns to the chosen rate as soon as you switch away."
            ),
            Section(
                title: "Close When Capture Stops",
                text:
                    "Closes a preview when its capture ends: when its source window closes, or when you choose Stop Capture. When off, the preview offers the source list again."
            ),
        ]
    )

    static let previewHiding = InfoPopoverContent(
        title: "Hiding",
        sections: [
            Section(
                title: "Hide Previews of Inactive Applications",
                text:
                    "Shows previews only while their application is the one you are using. Useful when all your previews are of one application, such as several EVE Online clients, and you want them out of the way while you use anything else."
            ),
            Section(
                title: "Hide the Focused Window's Preview",
                text:
                    "Hides the preview of the window you are using. Two previews placed on top of each other then always show the window you are not using, for switching back and forth."
            ),
            Section(
                title: "Always Shown",
                text:
                    "Previews stay visible in edit mode, while choosing a source, and while Overview's settings are in front."
            ),
            Section(
                title: "Hiding Every Preview",
                text:
                    "Hide All Previews in the menu bar hides them all at once. Settings > Shortcuts can give it a keyboard shortcut."
            ),
        ]
    )
}

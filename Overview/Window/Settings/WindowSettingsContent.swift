/*
 Window/Settings/WindowSettingsContent.swift
 Overview
*/

extension InfoPopoverContent {
    static let windowAppearance = InfoPopoverContent(
        title: "Appearance",
        sections: [
            Section(
                title: "Opacity",
                text: "How solid previews are, from mostly see-through to fully opaque."
            ),
            Section(
                title: "Shadows",
                text: "Draws a shadow around each preview, to set it apart from what is behind it."
            ),
        ]
    )

    static let windowSize = InfoPopoverContent(
        title: "Size",
        sections: [
            Section(
                title: "New Preview Size",
                text:
                    "The width and height of a new preview, in points. To resize a preview, drag its edges in edit mode."
            ),
            Section(
                title: "Synchronize Aspect Ratio",
                text:
                    "Keeps each preview at the same aspect ratio as its source window, so the picture is never stretched. The preview's height changes to suit its width. Applies to open previews straight away."
            ),
            Section(
                title: "Adjust Width Instead of Height",
                text:
                    "Keeps the preview's height and changes its width instead. Only shown while Synchronize Aspect Ratio is on."
            ),
        ]
    )

    static let windowVisibility = InfoPopoverContent(
        title: "Placement",
        sections: [
            Section(
                title: "Keep Previews on Top",
                text:
                    "Keeps previews above other windows, including full screen applications and the menu bar. When off, previews are ordinary windows that others can cover."
            ),
            Section(
                title: "Show on All Desktops",
                text:
                    "Shows previews on every desktop, including those of full screen applications. When off, each preview stays on the desktop where it was opened."
            ),
            Section(
                title: "Show in Mission Control",
                text:
                    "Includes previews among the windows Mission Control spreads out. When off, previews are hidden while Mission Control is open."
            ),
        ]
    )

    static let loginAndDock = InfoPopoverContent(
        title: "Login and Dock",
        sections: [
            Section(
                title: "Launch at Login",
                text:
                    "Starts Overview when you log in. macOS lists it in System Settings > General > Login Items, and may ask you to allow it there."
            ),
            Section(
                title: "Keep Overview in the Dock and App Switcher",
                text:
                    "Shows Overview in the Dock and in the app switcher (⌘-Tab) all the time. When off, Overview is in the menu bar only, and appears in the Dock and app switcher only while Settings is open."
            ),
        ]
    )

    static let restoringPreviews = InfoPopoverContent(
        title: "Restoring Previews",
        sections: [
            Section(
                title: "Save Previews on Quit",
                text:
                    "Remembers where each open preview is, and how big, when Overview quits. When off, the previews saved last time are kept."
            ),
            Section(
                title: "Restore Previews on Launch",
                text:
                    "Reopens the saved previews when Overview starts. A layout set to apply on launch, in Settings > Layouts, is used instead."
            ),
            Section(
                title: "Reopen Each Preview's Window",
                text:
                    "Restored previews and layouts also show the window each preview showed before, if it can be found: in the same application, with the same title. Window titles are saved on this Mac for this."
            ),
            Section(
                title: "Open a Preview if None Are Restored",
                text:
                    "Opens one new preview at launch when there were none to restore, so there is somewhere to choose a source."
            ),
        ]
    )
}

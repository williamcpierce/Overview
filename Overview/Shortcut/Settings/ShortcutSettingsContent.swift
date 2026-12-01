/*
 Shortcut/Settings/ShortcutSettingsContent.swift
 Overview
*/

extension InfoPopoverContent {
    static let previewShortcuts = InfoPopoverContent(
        title: "Preview Shortcuts",
        sections: [
            Section(
                title: "Setting a Shortcut",
                text:
                    "Click a field and press the keys. Shortcuts work from any application; click the cross in a field to remove its shortcut."
            ),
            Section(
                title: "Hide All Previews",
                text: "Hides every preview, and shows them again on the next press."
            ),
            Section(
                title: "Next and Previous Previewed Application",
                text:
                    "Switches to the application of the next or previous preview, from top to bottom and then left to right on screen. Several previews of one application count as one stop."
            ),
            Section(
                title: "Hold to Edit Previews",
                text:
                    "Turns on edit mode while the keys are held, to move and resize previews, and turns it off when they are released."
            ),
        ]
    )

    static let shortcutActivation = InfoPopoverContent(
        title: "Window Shortcuts",
        sections: [
            Section(
                title: "Summary",
                text:
                    "A window shortcut switches to a window by its title, from any application. Click a shortcut's field and press the keys to set it."
            ),
            Section(
                title: "Matching",
                text:
                    "A title must match a window's title exactly. If no window has that title, an application with that name is used instead. If several windows share a title, any of them may be chosen."
            ),
            Section(
                title: "Several Titles",
                text:
                    "Each press switches to the next title in the list after the window you are using, going back to the start after the last."
            ),
            Section(
                title: "Editing",
                text:
                    "The pencil edits a shortcut's titles and their order; the braces edit them as JSON. The switch turns a shortcut off without deleting it, and the cross deletes it."
            ),
        ]
    )

    static let shortcutWindowTitles = InfoPopoverContent(
        title: "New Window Shortcut",
        sections: [
            Section(
                title: "Entering Titles",
                text:
                    "Type one or more window titles, separated by commas, or choose open windows from \"Add open window\" to avoid typing them. Then click Add, and set the keys in the list above."
            ),
            Section(
                title: "Exact Titles",
                text:
                    "A title must match the window's title exactly, including capitals and punctuation. If a title contains a comma, add it with the pencil button afterwards. An application's name also works, and is used when no window has that title."
            ),
            Section(
                title: "Example",
                text:
                    "Titles \"Overview, Project Notes, Design\": with \"Project Notes\" in use, the shortcut switches to \"Design\", and pressing it again to \"Overview\"."
            ),
        ]
    )
}

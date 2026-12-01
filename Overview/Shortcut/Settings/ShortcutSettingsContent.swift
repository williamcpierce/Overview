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

    static let windowShortcuts = InfoPopoverContent(
        title: "Window Shortcuts",
        sections: [
            Section(
                title: "Summary",
                text:
                    "A window shortcut switches to a window by its title, from any application. Click a shortcut's field and press the keys to set it."
            ),
            Section(
                title: "Adding",
                text:
                    "Type one or more window titles, separated by commas, or choose open windows under \"Add an open window's title\" to avoid typing them. Then click Add, or press Return, and set the keys in the new row."
            ),
            Section(
                title: "Matching",
                text:
                    "A title must match a window's title exactly, including capitals and punctuation. If no window has that title, an application with that name is used instead. If several windows share a title, any of them may be chosen."
            ),
            Section(
                title: "Several Titles",
                text:
                    "Each press switches to the next title in the list after the window you are using, going back to the start after the last. With \"Overview, Project Notes, Design\" and \"Project Notes\" in use, the shortcut switches to \"Design\", and pressing it again to \"Overview\"."
            ),
            Section(
                title: "Editing",
                text:
                    "The switch turns a shortcut off without deleting it. The ⋯ menu edits its titles and their order, edits them as JSON, or deletes the shortcut. A title that contains a comma can be added there."
            ),
            Section(
                title: "Edit All as JSON",
                text:
                    "The braces beside the info button show every window shortcut as text, with its id, titles and whether it is on. Saving replaces all window shortcuts with what is in the text. A shortcut keeps its keys while its id is kept; one added without an id is new, and its keys are set in the list."
            ),
        ]
    )
}

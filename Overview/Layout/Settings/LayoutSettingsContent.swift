/*
 Layout/Settings/LayoutSettingsContent.swift
 Overview
*/

extension InfoPopoverContent {
    static let windowLayouts = InfoPopoverContent(
        title: "Layouts",
        sections: [
            Section(
                title: "Summary",
                text:
                    "A layout is a saved arrangement of previews: where each one is and how big. With Settings > General > Reopen each preview's window on, it also remembers which window each preview showed."
            ),
            Section(
                title: "Create",
                text: "Type a name and click Create to save the previews that are open now."
            ),
            Section(
                title: "Apply",
                text:
                    "The checkmark opens the layout's previews. Layouts can also be applied from the menu bar, under Apply Layout."
            ),
            Section(
                title: "Update and Delete",
                text:
                    "The arrows replace a layout with the previews that are open now. The cross deletes it."
            ),
            Section(
                title: "Open with Windows",
                text:
                    "The switch opens each of the layout's previews by itself, where the layout has it, whenever its window appears, for instance when a game client starts. A window is recognized by its title and application, so a game client is found again after a restart. A preview you close stays closed until its window has gone and come back. To change where previews open, arrange them and update the layout. With Settings > Captures > Close a preview when its capture stops on, each preview also closes when its window does."
            ),
            Section(
                title: "Edit as JSON",
                text:
                    "The braces show every layout as text, to copy, back up or change by hand, including each window's title and place, and opensWithWindows. Saving replaces all layouts with what is in the text."
            ),
        ]
    )

    static let layoutOptions = InfoPopoverContent(
        title: "Applying Layouts",
        sections: [
            Section(
                title: "Apply on Launch",
                text:
                    "Applies the chosen layout every time Overview starts, instead of restoring the previews from when it last quit."
            ),
            Section(
                title: "Close Open Previews First",
                text:
                    "Closes the previews that are open before applying a layout. When off, the layout's previews are added to them."
            ),
        ]
    )
}

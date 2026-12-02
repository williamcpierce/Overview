/*
 Update/Settings/UpdateSettingsContent.swift
 Overview
*/

extension InfoPopoverContent {
    static let updates = InfoPopoverContent(
        title: "Software Updates",
        sections: [
            Section(
                title: "Automatic Checks",
                text:
                    "Overview checks for a new version about once a day and offers it when there is one. Checking for and downloading updates are the only times Overview connects to the internet."
            ),
            Section(
                title: "Automatic Downloads",
                text:
                    "If automatic checking is on, Overview can also download updates in the background and install them the next time it quits, without asking."
            ),
            Section(
                title: "Beta Updates",
                text:
                    "Also offer test versions of Overview before they are released to everyone. They may be less reliable than regular releases."
            ),
            Section(
                title: "Check Now",
                text:
                    "Checks straight away, even if automatic checking is off. Also in the menu bar, under Help."
            ),
        ]
    )
}

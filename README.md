# Overview: Window Previews on macOS

Create live window previews for any application, and activate them efficiently with built-in task-switching

![Example Screenshot](https://downloads.williampierce.io/Banner.jpg)

## Community

For help, feedback and development updates, join the Discord:

[![Discord Banner](https://discord.com/api/guilds/1295309622445473865/widget.png?style=banner2)](https://discord.gg/ekKMnejQbA)

## Features

**Live Window Previews:** Real-time window previews with configurable frame rates and automatic hiding

**Quick Application Switching:** Switch applications through preview clicks or keyboard shortcuts

**Preview Customization:** Customize preview window appearance, visibility, and saving/restoration options

**Glanceable Info Overlays:** Display source app names, window titles, and focus status at a glance

**Saved Preview Layouts:** Save and restore collections of preconfigured preview windows

## System Requirements

-   macOS Ventura (13.0) or later
-   Screen Recording permission (required for window capture)

## Installation

1. Download the latest version from the Overview website [williampierce.io/overview/](https://williampierce.io/overview/).
2. Mount the disk image and drag Overview into your Applications folder.

## Usage

### Quick Start

1. Launch Overview and grant screen recording permission when prompted
2. Create a new preview window from the menu bar icon (⌘N)
3. Select a window to capture from the source windows list
4. Enable edit mode to move/resize preview windows
5. Customize behavior through the settings panel (⌘,)

### Controls

-   Left-click preview: switch to the source application
-   Right-click preview: context menu
    -   Edit Mode, to move and resize previews
    -   Stop capture
    -   Duplicate the preview
    -   Close the preview
-   `⌘N` new preview window
-   `⌘E` toggle edit mode
-   `⌘,` open settings

### Settings

Each settings tab has info buttons with more detail.

-   **Previews:** frame rate; hide previews for inactive applications or for the
    focused window; lower the frame rate of hidden previews; shortcut to hide all
-   **Windows:** opacity, default size, shadows; match the source's aspect ratio by
    height or width; Mission Control and all desktops; keep above other windows;
    launch at login; remember each preview's window; save and restore positions
-   **Overlays:** focus border; source title with position and alignment; source
    application icon
-   **Layouts:** save, apply and update arrangements, including which window each
    preview showed; apply one on launch; edit as JSON
-   **Shortcuts:** switch to windows by title or application name, cycling through
    several; cycle through previewed applications; hold to edit previews
-   **Sources:** block or allow applications and window titles; group the source
    list by application
-   **Updates:** check and download automatically; optionally include betas

## Privacy & Security

Overview requires Screen Recording permission to function, but:

-   Window content is only used for previews, and is never stored or sent
-   Window titles are saved on this Mac with layouts and shortcuts
-   Update checks are the only network requests the app makes
-   A diagnostic report is only created when you ask, and includes window titles

## Known Issues

-   **Notifications do not appear while previews are running:** macOS treats screen capture like screen sharing. Turn on "Allow notifications when mirroring or sharing the display" in System Settings > Notifications.
-   **Stage Manager:** previews can look distorted while Stage Manager is on.
-   **Window shortcuts:** titles must match the window's title exactly.

For the complete list of known issues, see [github.com/williamcpierce/Overview/issues](https://github.com/williamcpierce/Overview/issues?q=is%3Aopen+is%3Aissue+label%3Abug)

## Project Funding

Support Overview's development:

-   [GitHub Sponsors](https://github.com/sponsors/williamcpierce) (preferred)
-   [Patreon](https://www.patreon.com/overview_app)

100% of donations will be used for project expenses or reinvested in development - no profits will be distributed to any individuals.

See [FUNDING.md](https://github.com/williamcpierce/Overview/blob/main/FUNDING.md) for full details.

## Development

-   Xcode 26 or later; Swift 5 language mode; deployment target macOS 13
-   SwiftUI and AppKit, ScreenCaptureKit
-   [Defaults](https://github.com/sindresorhus/Defaults),
    [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) and
    [Sparkle](https://github.com/sparkle-project/Sparkle)

| Document | Contents |
| --- | --- |
| [ARCHITECTURE.md](ARCHITECTURE.md) | How the app is put together |
| [STYLE.md](STYLE.md) | Code conventions |
| [TESTING.md](TESTING.md) | Automated tests and checks to make by hand |
| [AGENTS.md](AGENTS.md) | Commands and pitfalls, for contributors and coding agents |

## License

This project is MIT licensed (see [LICENSE.md](https://github.com/williamcpierce/Overview/blob/main/LICENSE.md))

## Acknowledgments

The design, features, and general purpose of Overview are heavily inspired by [Eve-O Preview](https://github.com/Proopai/eve-o-preview).

Eve-O Preview was originally developed by StinkRay, and is currently maintained by Dal Shooth and Devilen.

Parts of this application include code derived from Apple Inc.'s ScreenRecorder sample code, used under the MIT License.

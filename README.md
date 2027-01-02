# Overview: Window Previews on macOS

Create live window previews for any application, and activate them efficiently with built-in task-switching

![Example Screenshot](https://downloads.williampierce.io/Banner.jpg)

## Community

For help, feedback and development updates, join the Discord:

[![Discord Banner](https://discord.com/api/guilds/1295309622445473865/widget.png?style=banner2)](https://discord.gg/ekKMnejQbA)

## Features

**Live Window Previews:** Real-time window previews with configurable frame rates and automatic hiding

**Quick Window Switching:** Switch to the exact previewed window through preview clicks or keyboard shortcuts

**Preview Customization:** Customize preview window appearance, visibility, and saving/restoration options

**Glanceable Info Overlays:** Display source app names, window titles, and focus status at a glance

**Audio Visualizer:** See which window's application just played a sound, such as a game client's alert

**Saved Preview Layouts:** Save and restore collections of preconfigured preview windows

## System Requirements

-   macOS Ventura (13.0) or later
-   Screen Recording permission (required for window capture)
-   Accessibility permission (required to switch to, minimize and close windows)

## Installation

1. Download the latest version from the Overview website [williampierce.io/overview/](https://williampierce.io/overview/).
2. Mount the disk image and drag Overview into your Applications folder.

## Usage

### Quick Start

1. Launch Overview and grant Screen Recording and Accessibility permission when
   prompted
2. Create a new preview window from the menu bar icon (⌘N)
3. Select a window to capture from the source windows list
4. Enable edit mode to move/resize preview windows
5. Customize behavior through the settings panel (⌘,)

### Controls

-   Left-click preview: switch to the source window, restoring it if minimized
-   Right-click preview: Edit Mode (to move and resize previews), Stop Capture,
    Duplicate Window, Source Window (minimize or restore, full screen, close),
    Close Window
-   Menu bar menu: New Window (`⌘N`), Edit Mode (`⌘E`), Hide All Previews, Apply
    Layout, Settings (`⌘,`); the keys work while the menu is open
-   Global shortcuts, set in Settings > Shortcuts: hide all previews, next and
    previous previewed application, hold to edit, and one per window shortcut
-   The menu bar icon shows when all previews are hidden, and when edit mode is on

### Settings

Every settings section has an info button explaining each of its options.

-   **General:** launch at login and keeping Overview in the Dock and app
    switcher; saving and restoring previews, and reopening each preview's window;
    switching to the exact window or only its application, moving the pointer
    slightly after a shortcut switches, and minimizing the application's other
    previewed windows when switching; checking and downloading updates
    automatically, optionally including betas
-   **Previews:** opacity, shadows, size of new previews and synchronizing their
    aspect ratio with the source's; on top, all desktops and Mission Control; hide
    previews of inactive applications or of the focused window
-   **Overlays:** focus border, around the exact window in use; audio meter for the sound each source's
    application plays, which keeps showing who made a sound until you switch to
    it; title with what to show, prefixes to trim from window titles, position and
    style;
    application icon
-   **Capture:** frame rate (down to 0 FPS, which pauses capture and blanks the preview, keeping its overlays and, if on, the audio meter's sound), 1 FPS while hidden or while the window is in use, closing a preview when its
    capture stops; grouping the source list by application, and a blocklist or
    allowlist by application and window title; how often window titles are checked (1 to 10 times a second)
-   **Layouts:** save, apply and replace arrangements, including which window each
    preview showed; apply one on launch; open each preview whenever its window
    appears, such as a game client starting; edit one or all as JSON
-   **Shortcuts:** hide or show all previews, hold to edit previews; switch to
    the next or previous previewed window, or to windows by title or application
    name

## Privacy & Security

Overview requires Screen Recording and Accessibility permission to function, but:

-   Accessibility is used only to raise, minimize, restore, close, make full
    screen and move source windows, and to tell which window is in use. Overview
    never types or clicks in other applications; the optional pointer nudge
    moves the pointer one point and back. It does not send one input to several
    game clients, which EVE Online's rules forbid.
-   Window content is only used for previews, and is never stored or sent
-   Window titles are saved on this Mac with layouts and shortcuts
-   Checking for and downloading updates are the only network requests the app makes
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

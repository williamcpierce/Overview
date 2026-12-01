# Architecture

## Overview

Each preview is its own borderless window with its own capture stream. A few
long-lived managers, created once by `OverviewAppDelegate` and passed down, hold
everything shared.

```
OverviewApp (menu bar, settings scene)
└── OverviewAppDelegate (creates and connects the managers)
    ├── PermissionManager ── OnboardingCoordinator
    ├── SourceManager ────── which windows exist and which has focus
    ├── PreviewManager ───── source list, edit mode, hide all
    ├── WindowManager ────── preview windows, layouts applied to screen
    │     └── per preview: PreviewWindow → PreviewView → CaptureCoordinator
    ├── LayoutManager ────── saved layouts
    ├── ShortcutManager ──── global shortcuts
    ├── SettingsManager ──── reset, diagnostic report
    └── UpdateManager ────── Sparkle
```

## Folders

| Folder | Contents |
| --- | --- |
| `Capture` | Stream lifecycle, error recovery, frames to a layer |
| `Layout` | Saved layouts and their settings |
| `Logging` | `AppLogger` and the in-memory history used by diagnostics |
| `Onboarding` | First-run permission flow |
| `Overlay` | What is drawn on top of a preview |
| `Permission` | Screen recording permission |
| `Preview` | A preview's view, visibility rules, source selection |
| `Settings` | Settings window, shared components, reset, diagnostics |
| `Shortcut` | Global shortcuts, cycling, editing titles |
| `Source` | Listing, filtering, matching and focusing source windows |
| `Update` | Sparkle |
| `Window` | Preview window creation, placement, behavior and storage |

## Capture

`CaptureCoordinator` owns one preview's capture and publishes its state.
`CaptureEngine` owns one `SCStream` and delivers it as an `AsyncThrowingStream`.

- Frames are not published state. Each one goes through `frames` to
  `CaptureView`, which puts its surface on its own layer. Published state
  redraws the whole preview, its overlays and window settings, so only the frame
  size is published, when it changes. The same goes for titles and focus: a value
  is assigned only when it differs.
- A start in progress is abandoned if the capture is stopped meanwhile.
- On a recoverable error the stream is replaced, up to three times, without
  leaving the capturing state. The attempts wait one, two and five seconds, and
  each looks the source up again first, since its window may have been replaced
  (the same window if it is still listed, otherwise one with its title in the
  same application). A stream that ran for five seconds before failing starts
  the attempts afresh; one that fails sooner counts as a failed attempt. Frames
  are no guide, since a still window sends none.
- A stream is sized for the preview, not the source: no more pixels than the
  preview window shows, in the source's shape, and never more than the source's
  size in points (`CaptureCoordinator.streamSize`). The window manager reports
  each preview's size in pixels when it is created, resized or moved to a display
  with another scale.
- A stream keeps the size it began with, so the coordinator reconfigures it when
  the source window is resized, and when a preview's size has held for 0.3
  seconds, so that dragging an edge does not reconfigure it continuously.
- A hidden preview can run at one frame a second (a setting).

## Sources and focus

`SourceManager` polls the window list once a second and publishes titles and
sizes, only when they change. A poll still running when the next is due is not
doubled up. Focus changes come from `NSWorkspace`.

Focus is known per process, not per window. Switching to a source activates its
application; raising one particular window would need Accessibility permission,
which Overview does not ask for. This is why cycling stops once per process.

Window shortcuts match an exact window title first, then an application name.

## Preview windows

`PreviewWindow` is borderless, so it cannot become key, and it may be placed
anywhere on the displays, including over the menu bar and Dock.
`WindowAccessor` applies window settings (level, desktops, Mission Control, shadow, aspect ratio)
whenever the preview's SwiftUI view updates, which is on a change of setting,
focus or state, not on every frame. So every window setting it applies is
observed by `PreviewView` and passed in; one read from storage inside it would
wait for an unrelated change.

`WindowManager` keeps the open previews. Closing one removes it from its lists
at once and stops its capture afterwards, so saving or cycling straight after a
close leaves it out. Layouts and saved previews are collected from that list.

`WindowInteraction` handles clicks, dragging and the right-click menu in AppKit.

## Persistence

Everything is in user defaults, through the Defaults package.

- Preferences are declared in each feature's `*SettingsKeys.swift` and listed in
  `Settings/Preferences.swift`.
- Layouts, shortcuts and open windows (`SavedWindow`) are JSON, read through
  `StoredJSON`, which copies anything it cannot read to `<key>.unreadable`
  before it can be overwritten.
- A `SavedWindow` may remember its source (`SavedSource`). It is matched only
  within the same application: the same window with the same title, then any
  window with that title, then the same window ID. IDs are reused after a
  restart, so the title comes first.
- Open previews are saved on quit only once this session has restored them.
  Quitting while setup is still open, or without permission, keeps the saved
  ones. If permission is granted later in the session, the saved previews open
  then.
- Key combinations are stored by KeyboardShortcuts under its own keys.

## Seams used by tests

Production code uses the defaults; tests pass substitutes.

| Where | Substitute for |
| --- | --- |
| `PermissionManager(accessCheck:)` | The system permission and setup flow |
| `SourceManager(listWindows:sourceFilter:focus:)` | The window list and app activation |
| `CaptureCoordinator(streamSource:)` | A screen capture stream |
| `ShortcutManager(registry:)` | Global hotkeys |
| `LaunchAtLogin(item:)` | The login item service |
| `UpdateManager(startingUpdater:)` | A running updater |

## Known limits

- `WindowServices`, `SourceServices` and `CaptureServices` are singletons.
- The settings window is recognized by its traits, since SwiftUI offers no handle
  to it (`NSWindow.isSettingsWindow`).
- The source list is polled; there is no system notification for new windows.

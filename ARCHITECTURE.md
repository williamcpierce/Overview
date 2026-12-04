# Architecture

## Overview

Each preview is its own borderless window with its own capture stream. A few
long-lived managers, created once by `OverviewAppDelegate` and passed down, hold
everything shared.

```
OverviewApp (menu bar, settings scene)
└── OverviewAppDelegate (creates and connects the managers)
    ├── PermissionManager ── OnboardingCoordinator
    ├── SourceManager ────── which windows exist, which has focus, which are minimized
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
| `Permission` | Screen Recording and Accessibility permission |
| `Preview` | A preview's view, visibility rules, source selection |
| `Settings` | Settings window, shared components, reset, diagnostics |
| `Shortcut` | Global shortcuts, cycling, editing titles |
| `Source` | Listing, filtering, matching, focusing and acting on source windows |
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
- A stream captures the window alone, without its child windows (macOS 14.2
  and later). A full screen window's toolbar is a child window that waits above
  the screen while hidden; captured with it, the picture was taller than the
  window, with a band at the top and a bar at the side, and changed shape as the
  toolbar slid in. Popovers and menus reaching outside a window would do the
  same. Before macOS 14.2 they are still captured.
- A hidden preview can run at one frame a second (a setting).
- With the audio meter on, the stream also captures the audio of the source
  window's application, one channel at a low rate, leaving out Overview's own.
  On the stream's audio queue, each buffer is transformed into frequencies and
  reduced to four bands, low to high, each the loudest frequency in it on a
  decibel scale (`AudioSpectrum`). Only buffers that are not silent reach the
  main actor. Their levels go through `CaptureCoordinator.audioLevels`, not
  published state, to the meter's own layers, which hold each level a moment and
  let it fall by themselves, since a silent application sends nothing. Fainter
  bars keep each band's peak after the sound ends (`AudioMeterPeaks`), so that
  the preview still says which client made it, until its application is
  switched to or, with a timed hold, until that time has passed since the latest
  sound, whatever is in use. Cleared peaks fade with the plate behind them. The
  audio output is added to every stream, so turning the meter on or off only
  reconfigures it.
- At 0 FPS (`isPaused`) the stream is closed and no frame is shown, so nothing is
  captured. With the audio meter on, the stream stays open instead for its sound
  (`isListening`), configured for as little picture as a stream can ask for, a
  16 pixel square at most once a minute, and its frames are dropped. Switching
  the meter on or off while paused opens or closes that stream; a higher frame
  rate reconfigures it for the preview again.

## Sources and focus

`SourceManager` reads the window server's list of windows (`WindowCensus`, from
`CGWindowListCopyWindowInfo`) at the title polling rate (Settings > Capture: 1 to 10 times a second, 2 by default), off the main thread, and publishes
titles and sizes, only when they change. The window server's connection is shared
with drawing, so a poll of ten times a second stalled the main thread for up to half a
second under many busy previews, which is why the rate is a setting and the default is
low. `SourceObserverService` restarts its timer when the rate changes. A poll still
running when the next is due is not doubled up. Focus changes come from `NSWorkspace`, and from the Accessibility observers below.

ScreenCaptureKit's own list of windows (`SCWindow`s, which a preview needs) is far
slower, and its cost grows with every window on the system, so it is not polled.
`SourceManager.filteredSources()` asks for it only when the census has changed or
the last answer is two seconds old, and requests made while one is under way share
it. Views must not observe `SourceManager` as a whole: it publishes every window's
title and size, so any change anywhere would redraw every preview. Follow the one
value needed, as `PreviewView` does for `isOverviewActive`.

Overview requires Accessibility permission as well as Screen Recording: the setup
flow does not continue without both. Everything still works, per application,
if Accessibility is withdrawn while Overview runs.

- **Finding a window.** `SourceWindowService` finds a source's Accessibility
  element among its application's windows by the window server's number, from
  the private `_AXUIElementGetWindow`, and failing that by the only window with
  its title and frame (`AccessibilityWindowMatch`). An application lists only the
  windows on the current desktop.
- **Other desktops.** A window not listed, such as a full screen window, is found
  by its element number with the private `_AXUIElementCreateWithRemoteToken`, as
  AltTab does (`OtherDesktopWindows`): numbers are tried in turn until a window
  element reports the window's number, usually within 10 ms, stopping at once if
  the application does not answer and after a quarter of a second at most. Only
  windows the window server still has are searched for. Found, it can be
  minimized, closed or taken in or out of full screen without leaving the
  current desktop. Switching to it uses the private SkyLight calls AltTab uses
  (`_SLPSSetFrontProcessWithOptions` and two `SLPSPostEventRecordTo` events that
  make it key, `SkyLightFocus`), then raises it; its application is not
  activated, which would show another of its windows. All are looked up at run
  time.
- **Switching.** `SourceFocusService` raises the window (restoring it if
  minimized, and making it the main window), then activates its application as
  before. A window shortcut finds its window by title in the window server's
  list; one that names an application leaves the window to the application.
- **The window in use.** `SourceManager.focusedWindowId` is the main window of the
  application in front, read off the main thread whenever focus may have changed,
  and published together with `focusedProcessId`. A preview is focused when its
  window is that one, or, where the window is not known, when its process is.
  Cycling then stops at each previewed window (`PreviewCycle`).
- **Observers.** `SourceAccessibilityObserver` watches the applications that have
  a preview (`SourceManager.previewedSources`, installed by the app): a change of
  main or focused window updates focus at once; a window opening, closing, being
  renamed, moved, resized, minimized or restored prompts one title check, at most
  every 50 ms. Polling continues as a safety net.
- **Minimized windows.** After those changes, `SourceManager.minimizedSources`
  says which previewed windows are minimized, and their previews say so.
- **Acting on a window.** The preview's Source Window menu minimizes, restores,
  closes or toggles full screen. As it opens, the window is asked in the
  background what it is doing and allows (`SourceWindowState`), and the open
  menu follows the answer (`SourceWindowMenu`): a full screen window cannot be
  minimized, and the full screen item says which way it goes. Overview never
  moves or resizes source windows.
- **Hung applications.** Every Accessibility call to another application gives
  up after half a second (`AccessibilityPermission.limitMessagingTime`), instead
  of six.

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

## Layouts that open with their windows

A layout can open each of its previews by itself whenever the preview's window
appears (`Layout.opensWithWindows`), for clients of a game that come and go.
`WindowManager` does this; `LayoutFollowing` decides which entries need a preview,
from lists alone, so it is tested without windows.

- A window is matched to an entry as a saved source is: same application, then
  title, preferring the same window ID. Windows already shown are left out before
  matching, so two entries with one title, such as two game clients that have not
  logged in, each get their own window.
- An entry is not opened again for the window it last opened for. A preview the user
  closes therefore stays closed until its window has gone and come back.
- Closing follows "Close a preview when its capture stops". With it on, the preview
  closes with its window. With it off, the preview waits on the source list, and is
  used again when the window comes back, so it is not doubled.
- A pass runs when the window list changes, a layout changes, a capture stops, and
  once the saved previews have been opened. It waits while saved previews are still
  looking for their windows, which could otherwise get a second preview.
- The previews are ordinary ones: saved on quit, in layouts, and closed by applying
  one. Where they open is edited like any layout: arrange them and update it, or
  edit its JSON.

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
| `SourceManager(listWindows:sourceFilter:focus:mainWindow:)` | The window list, app activation, and the window in use |
| `CaptureCoordinator(streamSource:)` | A screen capture stream |
| `ShortcutManager(registry:)` | Global hotkeys |
| `LaunchAtLogin(item:)` | The login item service |
| `UpdateManager(startingUpdater:)` | A running updater |

## Known limits

- `WindowServices`, `SourceServices` and `CaptureServices` are singletons.
- The settings window is recognized by its traits, since SwiftUI offers no handle
  to it (`NSWindow.isSettingsWindow`).
- The source list is polled; there is no system notification for new windows of
  applications without a preview. Previewed applications are also observed.
- `_AXUIElementGetWindow` is private. If a macOS release breaks it, windows are
  matched by title and frame, and identical lookalikes are left to activation.
- The SkyLight calls and `_AXUIElementCreateWithRemoteToken` are private too. If
  they go, a window on another desktop brings forward its application only, and
  cannot be acted on until its desktop is shown; tests check they are there.

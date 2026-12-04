# Testing

## Automated tests

Press ⌘U in Xcode, or run:

```bash
xcodebuild -project Overview.xcodeproj -scheme Overview -destination 'platform=macOS' test
```

The test target compiles the app's sources itself and never launches the app, so
it cannot touch your settings, check for updates or open the setup flow.

It takes about a minute, and needs the display awake: wrap the command in
`caffeinate -dis`. Windows open and close on screen while it runs, so run
one test session at a time: two at once share settings and interfere.

### Where tests are

Each file covers one area, named after it.

| File | Covers |
| --- | --- |
| `CaptureTests`, `PreviewTests` | Live previews (below) |
| `CaptureCoordinatorTests` | Stream recovery, races, frame delivery, stream size |
| `AudioMeterTests` | Frequency bands from sample buffers, and when a stream captures audio |
| `WindowManagerTests`, `WindowTests` | Opening, closing, saving and placing previews |
| `PreviewLogicTests` | When a preview shows, its title, size and the menu bar icon |
| `SourceTests` | Filtering, listing and finding windows again |
| `ShortcutTests`, `LayoutTests` | Shortcuts and their titles; layouts and JSON |
| `LayoutFollowingTests` | Layouts that open with their windows: the decisions, storage, and against test windows |
| `SettingsTests`, `InterfaceTests`, `NumberFieldTests` | Settings, help and screens |
| `StoredDataTests`, `ConfigurationTests` | Data from older versions; defaults, updates, permission |
| `DiagnosticsTests`, `CompatibilityTests`, `SystemIntegrationTests` | Report, symbols, login item, color panel |

`TestSupport` and `LivePreviewSupport` hold the shared base classes.

### Live preview tests

`CaptureTests`, `SourceListTests`, `PreviewBehaviorTests` and
`SavedSourcePreviewTests` run the real previews against windows the tests open. macOS lets a process capture its own
windows without Screen Recording permission, so none is needed. They check
pictures of the preview windows and drive the real right-click menu, and are
skipped before macOS 14.4.

Two limits: the source picker is drawn by SwiftUI and cannot be operated, so
tests make the same call it makes; and every source belongs to the test process,
so switching between applications is not covered.

New files in the app's folders are picked up by the tests automatically; add
them to the Overview target as usual.

## Check by hand before a release

- First run: the permission prompt appears and the setup buttons are readable
- Quit while the setup window is open, then grant permission: saved previews
  still reopen
- Diagnostic Report asks first and says the report includes window titles
- Previews of other applications, including full screen and other Spaces; a full
  screen Safari window's preview has its shape, with no band at the top or bar
  at the side, and keeps it while the pointer at the top of the screen brings
  down the menu bar and toolbar, which the preview does not show
- Picking a source from a preview's list, grouped and ungrouped
- The window titles editor for a shortcut (⋯ > Edit Window Titles): type, reorder,
  remove, save; the blue focus ring around each title field is not cut off
- Clicking a preview switches to its application
- Preview opacity below 100%: the title and audio meter cover the picture as they do
  when opaque, with the whole preview fading as one, at 0 FPS too
- At 0 FPS with the audio meter on, a real client's sound still moves its
  paused preview's bars; with the meter off, Activity Monitor shows Overview
  doing no capture work for paused previews (issue 25)
- The audio meter (Overlays > Audio Meter) with real applications: each preview's
  bars rise only with its own application's sound, such as one EVE client's alert
  among several, and low and high sounds move different bars; after the sound,
  faint bars stay on that preview until you switch to its client, or for the time
  chosen under Keep showing (then switching to it does not clear them, and its own
  sound is kept); cleared bars fade out with their background rather than
  vanishing; each Size draws the whole meter larger; the Background
  slider darkens or clears the plate behind the bars; turning it on and
  off while previews run takes effect without reopening them; previews look and
  switch as before with it on (issue 25)
- Pressing global shortcuts: a window shortcut, cycling and hold-to-edit
- Dragging and resizing previews in edit mode: after a resize, the picture is
  sharp again within a moment, also after moving a preview to another display
- Small text in a source, such as a game's interface, is as readable in a
  preview as it was in the previous release
- Where the color picker opens
- Opening the menu bar menu and closing it again leaves Overview out of the Dock
  and ⌘-Tab; choosing Settings puts it there, in front, until Settings closes
  (issue 420)
- With Settings open and Previews > "Show on all desktops" on, open and close Mission
  Control over a full screen application: the desktop does not change (issue 238)
- Dragging a preview over the menu bar, and that it stays there after a restart
- After the Mac sleeps and wakes, previews come back or offer the source list
- A layout reopens its windows after the applications have been restarted
- A layout that opens with its windows, with real game clients: each preview opens in
  its place as its client starts, and after Overview restarts no client has two; with
  "Close a preview when its capture stops" on, each closes with its client; a client
  that logs in after starting is found once the layout has its logged-in title
- The menu bar icon: two layers, the top filled, normally; two outlined while all
  previews are hidden; three, the middle filled, in edit mode; three outlined in
  edit mode while all are hidden
- Hide All Previews in the menu bar menu shows the keys set for it in Settings >
  Shortcuts, and changes when they do
- Settings: the tab bar looks different from the content, in light and dark mode
- Menu bar menu, including Help > Restart: one copy of Overview comes back, with
  its previews where they were
- Launch at login: it is listed in Login Items and starts after a restart
- Unplugging a display that has previews on it
- Check for updates, from the previous release to the new one

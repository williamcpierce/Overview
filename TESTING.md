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

### Live preview tests

`CaptureTests`, `SourceListTests`, `PreviewBehaviorTests` and
`SavedSourcePreviewTests` run the real
previews against windows the tests open. macOS lets a process capture its own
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
- Previews of other applications, including full screen and other Spaces
- Picking a source from a preview's list, grouped and ungrouped
- The pencil editor for a shortcut's titles: type, reorder, remove, save
- Clicking a preview switches to its application
- Pressing global shortcuts: a window shortcut, cycling and hold-to-edit
- Dragging and resizing previews in edit mode
- Where the color picker opens
- Dragging a preview over the menu bar, and that it stays there after a restart
- After the Mac sleeps and wakes, previews come back or offer the source list
- A layout reopens its windows after the applications have been restarted
- Menu bar menu
- Launch at login: it is listed in Login Items and starts after a restart
- Unplugging a display that has previews on it
- Check for updates, from the previous release to the new one

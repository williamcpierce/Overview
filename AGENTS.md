# Working in this repository

Overview is a macOS menu bar app that shows live, clickable previews of other
windows. It is a SwiftUI and AppKit app on ScreenCaptureKit, supporting macOS 13
and later, with three packages: Defaults, KeyboardShortcuts and Sparkle.

Read [ARCHITECTURE.md](ARCHITECTURE.md) before changing how things connect,
[STYLE.md](STYLE.md) before writing code, and [TESTING.md](TESTING.md) before
claiming something works.

## Commands

```bash
# build
xcodebuild -project Overview.xcodeproj -scheme Overview build

# test (about a minute; windows open on screen)
caffeinate -dis xcodebuild -project Overview.xcodeproj -scheme Overview -destination 'platform=macOS' test

# check formatting; use `format -i` in place of `lint --strict` to fix
xcrun swift-format lint --strict -r --configuration .swift-format Overview OverviewTests
```

## Before you finish

- Add or update tests for what changed, and run the whole suite.
- Run the formatting check.
- For a bug, first write a test that fails because of it.
- Say what you could not verify. Anything involving other applications, global
  key presses, permissions, displays or updating needs a person.

## Things that will catch you out

- **New source files** must be added to the Overview target (Xcode's File
  Inspector, or the membership list in `project.pbxproj`). The test target picks
  up everything in the app's folders by itself, so tests can pass while the app
  fails to build. Build both.
- **Run one test session at a time**, with the display awake. Sessions share a
  defaults domain, and a sleeping display stalls the live capture tests.
- **Tests never launch the app.** They compile its sources, so its settings,
  updater and setup flow are untouched. Keep it that way: do not add a test that
  starts Sparkle or asks for a permission.
- **Global shortcut handlers accumulate**, and a disabled name stays disabled.
  Remove the handler and enable the name before registering again.
- **`@State` does nothing in a class.**
- **SF Symbols** newer than macOS 13 draw nothing there, silently. Use
  `CompatibleSymbol`; a test checks every name.
- **Closing a preview** means ordering its window out. That does not make its
  view disappear, so `WindowManager.closeWindow` releases things itself.
- **A hidden window is not a closed one.** ScreenCaptureKit keeps listing it, and
  its stream pauses without an error.
- **Nothing per frame may be published.** An `@Published` change redraws the whole
  preview and reapplies its window settings. Frames reach `CaptureView` through
  `CaptureCoordinator.frames`; assign other published values only when they differ.
- **`OverviewApp.swift` and `OverviewAppDelegate.swift` are not compiled into the
  tests.** Logic worth testing belongs in a type in one of the app's folders.

## Do not break

- **Stored settings.** Users upgrade across many versions. A new field in saved
  data must be optional or decoded with a default, and a key's name must not
  change. See `StoredDataTests`.
- **The update path**: `SUPublicEDKey`, `SUFeedURL`, the bundle identifier and
  increasing build numbers. A mistake here cannot be fixed by an update.
- **A new setting** goes in `Settings/Preferences.swift`, so that reset and the
  diagnostic report include it. A test fails otherwise.
- **Privacy.** Window titles can be personal. Nothing leaves the machine except
  checking for and downloading updates, and logs are only written out when the
  user asks for a report.

## Releases

Releases, signing and publishing are done by the maintainer. Do not change
version numbers or `appcast.xml` unless asked to prepare a release.

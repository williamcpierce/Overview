# Style Guide

Code should explain itself through names and structure. Comments say what the
code cannot: why, and what would go wrong otherwise.

## Formatting

`swift-format` with the settings in `.swift-format` decides layout: four spaces,
100 columns. CI-style check:

```bash
xcrun swift-format lint --strict -r --configuration .swift-format Overview OverviewTests
```

The build has no compiler warnings. Keep it that way.

## Files

One main type per file, in the folder of its feature, named after the type.
Each file starts with its path, the project name and, where useful, what it is
for. Authorship is recorded by git.

```swift
/*
 Capture/CaptureEngine.swift
 Overview

 Owns one capture stream.
*/
```

Within a type, group members under short comments (`// Dependencies`,
`// Published State`, `// Private State`), then `// MARK: -` sections for public
and private methods.

## Types and state

- Prefer value types and pure functions for decisions, so they can be tested
  without windows or permissions (`PreviewVisibility`, `PreviewCycle`,
  `SourceListing`).
- Keep logic out of views. A view reads state and forwards actions.
- Types with published state are `@MainActor`.
- `private` by default; `private(set)` for state others only read.
- Pass dependencies into initializers. Add a parameter with a default when a test
  needs a substitute, and say that is why.

## Comments

- Use `///` for what a type or method is for, when the name is not enough.
- Explain workarounds where they happen, including the macOS version if known.
- Do not narrate what the next line does.

## Errors

- Do not discard an error silently. Log it, or show it to the user if they asked
  for the action.
- Never overwrite stored data that could not be read.

## Logging

Each type that logs has one `logger` for its category (`capture`, `interface`,
`settings`, `shortcuts`, `sources`).

| Level | For |
| --- | --- |
| `debug` | Detail useful while developing |
| `info` | State changes and finished operations |
| `warning` | Something unexpected that was handled |
| `error`, `logError` | Failures |

Messages at `info` and above are kept for the diagnostic report, which the user
may share: include what helps to diagnose, and nothing more. Do not log in loops
that run every frame or every second.

## Tests

- Name a test after the behaviour: `testAHiddenWindowIsStillFound`.
- Note the issue number when it is the reason for the test.
- Wait for a condition rather than sleeping for a fixed time, where possible.
- Prefer checking what the user would see to checking internal state.

# Change log: only one copy of the app (MainActivity singleTask)

Implements plan: `plans/20261211_093948_single_task_main_activity.md`

## What changed

- `android/app/src/main/AndroidManifest.xml`
  - `MainActivity` `android:launchMode` changed from `singleTop` to `singleTask`.
  - Added a comment above the activity explaining why: one `MainActivity`
    (one Flutter engine) on the device; shares from other apps go to
    `onNewIntent` instead of starting a second copy in the other app's task.
- `docs/architecture.md`
  - Added a short paragraph after the list of native Android pieces that
    records the single-copy rule.

No Dart, Kotlin or ARB code changed. The existing `onNewIntent`
(`prepareSharedFiles`, `setIntent`, `handleGhostScanIntent`) and the
`getMediaStream()` listener in `scanner_screen.dart` already handle a new
intent in the running copy.

## Why

A share from the Files app started a second `MainActivity` inside the Files
task. Two Flutter engines in one 32-bit process caused a Dart "Out of memory"
crash in a debug build. Release builds would also make the second copy.

## Known side effects (accepted in the plan)

- After a share, Back from QR Forge does not return to the sharing app; use
  Recents.
- Tapping the launcher icon closes any other app's screen (for example "Add
  contact") that QR Forge opened on top of itself.

## Not yet verified

- `flutter analyze`, `flutter test` and the on-device checks in the plan's
  "How to test" section are still to be run.

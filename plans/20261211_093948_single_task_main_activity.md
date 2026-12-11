# Keep only one copy of the app open (MainActivity singleTask)

**Status:** completed

## Why

On-device testing on 2026-12-11 found one crash. The debug app closed with a
Dart "Out of memory" error. At that moment two copies of the app were open in
the same 32-bit process:

- one in the app's own task (its own card in Recents), and
- one inside the Files app's task, started by a share from Files.

The same share worked fine when only one copy was open.

The app must never have two copies open. There must be only one copy on the
whole device.

## Cause

`MainActivity` uses `android:launchMode="singleTop"`. `singleTop` reuses the
activity only when it is already on top **of the same task**. A share from
another app starts the activity inside that other app's task. So Android makes
a second `MainActivity`, and each copy starts its own Flutter engine (a full
Dart VM isolate with the whole app). Two engines in one 32-bit process use up
the memory, most of all in debug mode (JIT, no tree shaking).

This is not debug-only. Release builds also make the second copy; they only
use less memory, so the crash is less likely there.

## Fix

Change `MainActivity` to `android:launchMode="singleTask"`.

- `singleTask` means: at most one `MainActivity`, always at the root of the
  app's own task. A share (or any other start) from another app brings the
  existing task to the front and delivers the new intent to
  `onNewIntent`, instead of making a new copy.
- The code already handles a new intent in a running copy:
  - `MainActivity.onNewIntent` already calls `prepareSharedFiles(intent)`,
    `setIntent(intent)` and `handleGhostScanIntent(intent)`.
  - `scanner_screen.dart` already listens with
    `ReceiveSharingIntent.instance.getMediaStream()`.
  - `GhostScanCaptureService` starts `MainActivity` with
    `NEW_TASK | SINGLE_TOP | CLEAR_TOP`, which works the same with
    `singleTask`.
- `GhostScanActivity` and `ScanBubbleShortcutActivity` are already
  `singleInstance` in their own tasks, so they are not affected.
- The `dev` and `prod` flavors have different package names, so each keeps
  its own task affinity. The two flavors can still be installed side by side
  (that is two different apps, not two copies of one app).

Also update the comment/docs so the reason is kept:

- Add a short comment above `launchMode` in the manifest saying why it is
  `singleTask` (one Flutter engine only; shares go to `onNewIntent`).
- Add one line to `docs/architecture.md` where the Android side / share
  handling is described.

## Files to change

- `android/app/src/main/AndroidManifest.xml` — `singleTop` → `singleTask`,
  plus a comment.
- `docs/architecture.md` — one line on the single-copy rule.

No Dart, ARB or Kotlin code changes.

## Side effects (known and accepted)

- After a share from Files, the user lands in QR Forge's own task, not inside
  Files. Back from QR Forge does not return to Files; the user goes back
  through Recents. This is the normal behavior for single-copy apps.
- If the user opens another app's screen from QR Forge (for example "Add
  contact" or "Add to calendar") and then taps the QR Forge launcher icon,
  that other screen on top of QR Forge is closed. The user's draft in that
  screen is lost. This is a small risk; those screens were opened from QR Forge
  and are short tasks.

## Security impact

Manifest change only (launch mode of an exported activity). No new
permission, no new exported component, no change to what intents are
accepted. `prepareSharedFiles` still copies shared files into private cache
before Dart sees them, in both the new-launch and the `onNewIntent` path.

## How to test (on a dev phone)

1. `flutter analyze` and `flutter test` stay clean.
2. Open QR Forge. Go to Files, share an image to QR Forge. Expected: the
   existing QR Forge comes to the front and scans the image. Recents shows
   only one QR Forge card; Files' card does not hold a QR Forge screen.
3. Repeat with a PDF share, and with "share" while QR Forge is fully closed.
4. Share twice in a row from Files. Expected: still one copy; the second
   share is handled.
5. GhostScan tile and Scan bubble still open the result in QR Forge.
6. Optional: `adb shell dumpsys activity activities | findstr MainActivity`
   shows one `MainActivity` record only.

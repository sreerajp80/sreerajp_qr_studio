# Fix shared PDFs, the bubble in GhostScan captures, and the overlay page Back button

**Status:** completed

## Why

On-device testing on 2026-12-11 (two Android 10 dev phones) found three bugs:

1. **Sharing a PDF from the system Files app fails.** The app shows a huge
   SnackBar with a raw Java stack trace (`PdfRendererException: File not found`)
   that runs off the screen.
2. **The Scan bubble spoils GhostScan captures that do not start from the
   bubble.** With the bubble on, the GhostScan tile (and "Scan Screen Now"
   inside the app) captures the bubble too. When it sits on a QR code's corner
   square, nothing is found. With the bubble moved away, the same scan works.
3. **Back from the "Display over other apps" page does not return to QR Forge.**
   It lands in whatever the Settings app last showed (Developer options on the
   test phone).

## Causes

1. **Shared PDF**
   - `receive_sharing_intent` turns a `com.android.externalstorage.documents`
     URI into a plain path (`/storage/emulated/0/Download/…`). The app has no
     storage permission (removed on purpose), so `pdfx` cannot open that path.
     Content URIs from other providers (for example Gallery) are copied into
     the cache by the plugin, which is why image shares from Gallery work.
   - `MediaScanService` puts the raw exception text (`'$e'`) into the message
     arguments, and four ARB strings show it through an `{error}` placeholder.
     A user should never see this text (hard rule 4, security rule on logging).
2. **Bubble in captures.** `ScanBubbleService` hides the bubble only in
   `onBubbleTapped()`. `GhostScanActivity` and `GhostScanCaptureService` only
   ask it to come back when `fromBubble` is true. Other sources never hide it.
3. **Overlay page.** `ScanBubbleService.overlayPermissionIntent()` always adds
   `FLAG_ACTIVITY_NEW_TASK`, so the page opens in the Settings app's own task
   and Back follows that task's history.

## Fix

### 1a. Copy shared files into the app's cache before the plugin reads them

In `MainActivity.dropUnreadableSharedFiles()` (renamed to
`prepareSharedFiles()`), for each shared stream the app can read:

- Copy it to `cacheDir/shared_in/` under a name the app chooses
  (`shared_<time>.<ext>`, extension from the MIME type: `.pdf` or the image
  type). The sender's file name is never used, so no path tricks are possible.
- Replace `EXTRA_STREAM` with the `file://` URI of the copy. The plugin then
  returns that path as-is, and the Dart side reads it as a normal file.
- Copy at most the import limit + 1 byte (`maxImportPdfMb` = 100 MB for PDFs,
  `maxImportImageMb` = 50 MB for images, passed in as native constants). A
  bigger file then fails the existing size check in `MediaScanService` and
  shows the existing "too large" message. It is never read in full.
- Empty `shared_in/` before each new share, so only the newest one is kept.
  `cacheDir` is already outside backups (`docs/security.md` §10).
- Unreadable streams are still dropped, as today.

The copy runs on the main thread, as the plugin's own copy already does today.
A 100 MB copy can take a second or two. That is acceptable for a share, and
the size cap stops anything worse.

**Option I did not choose:** asking for storage permission. It is removed on
purpose (scoped storage, hard rule 3), and it would not help for other
providers.

### 1b. Never show raw exception text

- `lib/services/media_scan_service.dart`: stop passing `args: {'error': '$e'}`
  in the four catch blocks. The error is still logged through `AppLogger`.
- `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb`: remove the `{error}`
  placeholder from `errorMediaImagePickFailed`, `errorMediaImageAnalyzeFailed`,
  `errorMediaPdfPickFailed` and `errorMediaPdfScanFailed`. They become short,
  friendly sentences (for example English "Could not open this PDF. It may be
  damaged or protected."). Update the `@key` descriptions too.
- `lib/l10n/app_message_text.dart`: call the four getters without an argument.
- Run `flutter gen-l10n`.

### 2. Hide the bubble for every capture

- `ScanBubbleService`: add `ACTION_HIDE` and a `hideForCapture(context)` helper.
  It hides the bubble and starts the same 15-second fallback timer the tap
  uses. If the bubble is not running, it does nothing.
- `GhostScanActivity.onCreate()`: call `ScanBubbleService.hideForCapture(this)`
  for every source. The bubble is then gone before the consent prompt, and well
  before the frame is taken 500 ms after consent.
- `GhostScanCaptureService.stopForegroundAndSelf()`: always call
  `ScanBubbleService.showAgain(this)`, not only when `fromBubble`. The cancel
  paths already call it for every source.

### 3. Open the overlay page inside the app's own task

- `ScanBubbleService.overlayPermissionIntent(context, newTask: Boolean = true)`.
- `MainActivity` (`openOverlayPermissionSettings`) passes `newTask = false`, so
  Back returns to the Scan bubble screen. `ScanBubbleShortcutActivity` keeps
  `NEW_TASK`, because it finishes at once.

## Files to change

- `android/app/src/main/kotlin/in/sreerajp/qr_studio/MainActivity.kt`
- `android/app/src/main/kotlin/in/sreerajp/qr_studio/ScanBubbleService.kt`
- `android/app/src/main/kotlin/in/sreerajp/qr_studio/GhostScanActivity.kt`
- `android/app/src/main/kotlin/in/sreerajp/qr_studio/GhostScanCaptureService.kt`
- `lib/services/media_scan_service.dart`
- `lib/l10n/app_message_text.dart`
- `lib/l10n/app_en.arb`, `lib/l10n/app_ml.arb`, `lib/l10n/app_sa.arb`
- `lib/l10n/gen/*` (generated)
- `test/services/media_scan_service_test.dart`: add a test that a failing PDF
  open returns `mediaPdfScanFailed` with no `error` argument.

No new dependencies. No manifest or permission changes.

## Security impact

Touches storage (shared files are now copied into the app's private cache) and
platform folders. Hardening, not loosening: the copy has a size cap, a name the
app chooses, and only the newest share is kept. No storage permission is added.
Raw exception text no longer reaches the screen.

## Checks

- `dart format .`, `flutter analyze` (zero issues), `flutter test`.
- On a dev phone with a dev build:
  - share a PDF with codes and one with no codes from the Files app;
  - share an image from Gallery;
  - share a PDF over 100 MB, if one is handy (should say "too large");
  - GhostScan tile with the bubble placed over a QR's corner square;
  - "Scan Screen Now" with the bubble on;
  - overlay page, then Back.
- Malayalam and Sanskrit wording of the four changed strings: flag for a
  native reader in the change log.

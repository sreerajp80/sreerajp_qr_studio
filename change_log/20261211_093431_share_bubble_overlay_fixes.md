# Shared PDFs, the bubble in GhostScan captures, and the overlay page Back button

Implements plan: [plans/20261211_090847_share_bubble_overlay_fixes.md](../plans/20261211_090847_share_bubble_overlay_fixes.md)

## What changed

### 1. Sharing a PDF or image into the app

- `android/app/src/main/kotlin/in/sreerajp/qr_studio/MainActivity.kt`
  - `dropUnreadableSharedFiles()` is replaced by `prepareSharedFiles()`. It runs
    in `onCreate()` and `onNewIntent()`, before the share plugin reads the
    intent. Each shared content URI is copied to `cacheDir/shared_in/` as
    `shared_<time>_<n>.<ext>`. The app picks the name; the sender's file name is
    never used. Then the intent points at the copy (`file://`).
  - Only images and PDFs are copied. At most the import limit + 1 byte is
    copied (100 MB for PDFs, 50 MB for images, same as `AppConstants`). A bigger
    file then gets the existing "too large" message and is never read in full.
  - `shared_in/` is emptied before each new share. "Delete all data" already
    empties the whole cache folder.
  - **Extra hardening (not in the plan):** only `content://` URIs are taken. A
    `file://` URI from another app is dropped, because it could point at this
    app's own private files. Our own copies (`file://` inside `shared_in/`) are
    kept, so the intent survives the activity being recreated.
  - The unused `canRead()` helper was removed.
- `lib/services/media_scan_service.dart`: the four failure results no longer
  carry the raw exception text (`args: {'error': '$e'}`). The error is still
  logged through `AppLogger`.
- `lib/l10n/app_message_text.dart`: the four getters are called without an
  argument.
- `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb`: `errorMediaImagePickFailed`,
  `errorMediaImageAnalyzeFailed`, `errorMediaPdfPickFailed` and
  `errorMediaPdfScanFailed` lost their `{error}` placeholder and are now short,
  friendly sentences. The `@key` descriptions say the technical error is only
  logged. `lib/l10n/gen/*` was regenerated with `flutter gen-l10n`.

### 2. The Scan bubble is hidden for every capture

- `ScanBubbleService.kt`: new `ACTION_HIDE` and `hideForCapture(context)`. These
  hide the bubble and start the same 15-second fallback timer the tap uses
  (shared `hideWithFallback()`).
- `GhostScanActivity.kt`: `onCreate()` calls `ScanBubbleService.hideForCapture()`
  for every source: tile, in-app "Scan Screen Now", and the bubble itself.
- `GhostScanCaptureService.kt`: always calls `ScanBubbleService.showAgain()` when
  done, not only for bubble captures.

### 3. Overlay permission page opens in the app's own task

- `ScanBubbleService.overlayPermissionIntent(context, newTask = true)`: the
  `NEW_TASK` flag is now optional.
- `MainActivity.kt` (`openOverlayPermissionSettings`) passes `newTask = false`.
  `ScanBubbleShortcutActivity` keeps `NEW_TASK`, because it finishes at once.

### Tests

- `test/l10n/app_message_text_test.dart`: removed the sample `error` arguments.
  Added a test that the four media failure messages never show an error string,
  even if one is passed.
- `test/services/media_scan_service_test.dart`: added two tests. A PDF that
  cannot be opened returns `mediaPdfScanFailed` with no arguments. An image the
  decoder cannot read returns `mediaImageAnalyzeFailed` with no arguments.

## Checks run

- `dart format`: clean. `flutter analyze`: no issues. `flutter test`: all 1082
  tests pass. `tool/check_sanskrit_hindi_markers.sh`: passes.
- On a dev phone (Android 10) with a dev debug build:
  - PDF with codes shared from the system Files app: the "PDF codes (5)" list opens. ✅
  - PDF with no codes shared from Files: "No barcodes or QR codes found in PDF
    document." ✅
  - Two PDFs shared at once: both copied, the old copy cleared, the first one
    scanned. ✅
  - Broken PDF shared from Files: "Could not open this PDF. It may be damaged
    or password-protected." No stack trace. ✅
  - GhostScan tile with the bubble placed over a QR code's corner square: the
    bubble hides, the code is read, and the bubble comes back. ✅
  - "Scan Screen Now" with the bubble on: the code in the app behind is read. ✅
  - Overlay page with Developer options left open in Settings, then Back: lands
    on the app's Scan bubble screen. ✅
- Not checked: a share over 100 MB (no such file at hand); Android 11+ (both
  test phones run Android 10).

## Seen during testing (not caused by this change)

- Once, the debug build closed with a Dart VM "Out of memory" abort. Two app
  windows (two Flutter engines) were open in the same 32-bit process: one in the
  app's own task, one opened by the share in the Files app's task. The same
  share ran fine with only one engine. Worth watching in a release build. A
  `launchMode` change for the share would avoid the second engine. Not done here.
- In the debug build, a share that opens a new window shows a white screen for
  about 15 seconds while Flutter starts.

## Needs native-reader review

The new Malayalam and Sanskrit wording of the four messages:

| Key | Malayalam | Sanskrit |
|---|---|---|
| `errorMediaImagePickFailed` | ഈ ചിത്രം തുറക്കാൻ കഴിഞ്ഞില്ല. മറ്റൊന്ന് തിരഞ്ഞെടുക്കുക. | इदं चित्रम् उद्घाटयितुं न शक्यते। अन्यत् चित्रं चीयताम्। |
| `errorMediaImageAnalyzeFailed` | ഈ ചിത്രം വായിക്കാൻ കഴിഞ്ഞില്ല. ഇത് കേടായതാകാം. | इदं चित्रं पठितुं न शक्यते। एतत् क्षतं स्यात्। |
| `errorMediaPdfPickFailed` | ഈ PDF തുറക്കാൻ കഴിഞ്ഞില്ല. മറ്റൊരു ഫയൽ തിരഞ്ഞെടുക്കുക. | इदं PDF उद्घाटयितुं न शक्यते। अन्या सञ्चिका चीयताम्। |
| `errorMediaPdfScanFailed` | ഈ PDF തുറക്കാൻ കഴിഞ്ഞില്ല. ഇത് കേടായതോ പാസ്‌വേഡ് കൊണ്ട് സംരക്ഷിച്ചതോ ആകാം. | इदं PDF उद्घाटयितुं न शक्यते। एतत् क्षतं कूटशब्दरक्षितं वा स्यात्। |

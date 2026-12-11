# Change log — stale StegoQR error and six smaller result/PDF issues

Implements plan: `plans/20261211_074145_stego_error_and_ui_fixes.md`

## What changed

### Bug: old error stayed after a good unlock
- `lib/models/stego_qr_data.dart`, `lib/models/encrypted_payload_data.dart`: `copyWith`
  has a new `clearError` flag (`error: clearError ? null : (error ?? this.error)`).
- `lib/services/stego_qr_service.dart`, `lib/services/encrypted_payload_service.dart`:
  every successful unlock passes `clearError: true` (StegoQR, AirQR, JSON envelope,
  generic ciphertext).
- Small change from the plan: `ScanProvider` was not changed. Every unlock result
  already sets a new error or clears it, so an extra reset there was not needed.

### 1. Empty passphrase
- `lib/screens/result_screen.dart`: the dialog stays open and shows
  "Passphrase cannot be empty" (or the new "Enter the session code" for AirQR) under
  the field. Typing removes the message. Unlock and the keyboard "done" key use one
  check.

### 2. Raw English words
- New `lib/l10n/content_type_labels.dart` (UI/l10n layer): `contentTypeLabel` and
  `payloadTypeLabel`, which reuse the existing translated `labelHistoryType…` keys.
- Used for the PDF list badge and "Detected Type". The Wi-Fi badge shows the existing
  "None (open)" label for `nopass`; WPA / WEP stay as protocol names.

### 3. Zero size for TalkBack
- Flutter's own accessibility tree gives Copy, Share and Save all a real size and the
  button role. New guard tests check this.
- Device check (dev build only, on one phone): adb could not bring the app to the
  front, because the phone's vendor security setting blocks it. That setting was not
  changed. But the dump of the home screen showed the cause: on this phone,
  `uiautomator` stops at about y = 1449 of 1600, and reports `[0,0][0,0]` for anything
  below that, even the launcher's own clearly visible dock icons. Copy, Share and Save
  all sit at the bottom of the screen, so they get the same zero size.
- Conclusion: most likely a `uiautomator` reporting artefact on this phone, not a
  TalkBack problem. **Not yet confirmed with TalkBack itself.** Suggested manual check:
  turn on TalkBack and swipe to the bottom buttons.
- The dev app was already installed on the phone. It was updated in place (data kept)
  and not uninstalled. The test image was deleted from the phone.

### 4. PDF list closed after opening one item
- `lib/screens/widgets/pdf_scan_results_sheet.dart`: tapping an item no longer closes
  the sheet. The result screen opens on top and Back returns to the list.

### 5. Look-alike brand names
- `lib/services/url_safety_service.dart`: new `brandLookalikeOf(host)`, used by
  `checkSuspiciousPatterns` as the new pattern `patternBrandLookalike` (severity high,
  in `lib/models/safety_check_result.dart`). It swaps look-alike characters
  (`1→l/i`, `0→o`, `3→e`, `4→a`, `5→s`, `7→t`, `8→b`, `rn→m`, `vv→w`) and compares with
  14 often-faked brands. Brands of 6+ letters also match one letter off (`paypai`).
  The brand's own site (`paypal.com`, `mail.google.com`, `amazon.co.in`) is not
  flagged.
- `http://paypa1-secure-login.com` now gets high (50) + no HTTPS (25), about 25 %.

### 6. Cut-off text on a 360 dp screen
- Agreed change from the plan: wrapping to 2 lines was not enough in Malayalam and
  Sanskrit, so the bottom buttons now say just "Copy" / "Share" (new keys
  `actionResultCopy`, `actionResultShare`). TalkBack still reads the full name
  ("Copy Decoy Text", and so on) through `semanticsLabel`.
- The passphrase dialog title now wraps instead of overflowing (found by the new test).

## New strings (please have a native reader check these)

| Key | en | ml | sa |
| --- | --- | --- | --- |
| `errorAirQrCodeEmpty` | Enter the session code | സെഷൻ കോഡ് നൽകുക | सत्र-सङ्केतं लिखतु |
| `labelPatternBrandLookalike` | Fake brand name | വ്യാജ ബ്രാൻഡ് പേര് | कपट-व्यापारनाम |
| `actionResultCopy` | Copy | പകർത്തുക | प्रतिलिखतु |
| `actionResultShare` | Share | പങ്കിടുക | विभजतु |

## Tests
- New: wrong → right passphrase clears the error (StegoQR service, encrypted payload
  service for StegoQR / AirQR / JSON envelope, model, and the result screen); empty
  passphrase dialog; no cut-off button text at 360 dp in en / ml / sa; Copy / Share /
  Save all semantics size; PDF badges translated and list stays open; Wi-Fi open badge
  in 3 languages; brand look-alike positives and real-brand negatives.
- Changed: `test/screens/widgets/result_sheets_test.dart` now expects the PDF list to
  stay open; result screen tests use the short labels.
- The narrow-screen test checks button text only. The test font draws every letter as
  a wide box, so app-bar titles look about twice as long as on a phone.
- `flutter gen-l10n`, `dart format`, `flutter analyze` (no issues), `flutter test`
  (all pass).

## Not done (noted in the plan)
- PDF "Save all" builds history records inside the widget, and opening an item
  already saves it, so Save all can save that item twice.

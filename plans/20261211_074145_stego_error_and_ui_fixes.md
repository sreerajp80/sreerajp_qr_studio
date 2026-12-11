# Fix stale StegoQR error and six smaller result/PDF issues

**Status:** completed

## Issues

**Bug — old error stays after a good unlock.** After a wrong passphrase and then the
right one, the red "Decryption failed" box stays under "StegoQR unlocked".
`StegoQrData.copyWith` and `EncryptedPayloadData.copyWith` use `error ?? this.error`,
so passing nothing keeps the old error. No success path clears it. All encrypted types
(StegoQR, universal encrypted payload, AirQR) share this.

1. Empty passphrase: the dialog closes with no message (`result_screen.dart` ~line 709
   only acts when the text is not empty).
2. Raw English words in the UI:
   - PDF list badge shows `item.format.name` ("text", "url").
   - "Detected Type:" shows `payload.type.name.toUpperCase()` / `scanType.name.toUpperCase()`
     ("WIFI").
   - Wi-Fi card badge shows `securityType.toUpperCase()` ("NOPASS").
3. Copy / Share (result screen bottom bar) and Save all (PDF sheet) report a zero size to
   Android accessibility, so TalkBack may not reach them. Cause not yet confirmed.
4. Tapping one item in the PDF results closes the sheet, so Save all is lost.
5. Look-alike brand names (`paypa1-secure-login`) are not caught; only "no HTTPS" fires.
6. On a 720 px wide screen (about 360 dp) button labels are cut off ("Share Decoy T…").

## Files to change

- `lib/models/stego_qr_data.dart`, `lib/models/encrypted_payload_data.dart`
- `lib/services/stego_qr_service.dart`, `lib/services/encrypted_payload_service.dart`
- `lib/screens/result_screen.dart`
- `lib/screens/widgets/pdf_scan_results_sheet.dart`
- `lib/screens/widgets/wifi_action_card.dart`
- `lib/screens/widgets/history_card.dart` (reuse its type labels)
- new `lib/l10n/content_type_labels.dart` (shared l10n helper, UI layer)
- `lib/services/url_safety_service.dart`, `lib/models/app_message.dart`,
  `lib/models/safety_check_result.dart`, `lib/l10n/app_message_text.dart`
- `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` (+ `flutter gen-l10n` output)
- tests: `test/models/stego_qr_data_test.dart`, `test/services/encrypted_payload_service_test.dart`,
  stego service test, URL safety test, a widget test for the dialog / PDF sheet / narrow width

## Fix plan

**Bug.** Add `bool clearError = false` to both `copyWith` methods
(`error: clearError ? null : (error ?? this.error)`), the same pattern
`ScanCameraState` already uses. Every success return in both services passes
`clearError: true`. Also clear the error at the start of each unlock attempt in
`ScanProvider`, so a cancelled biometric prompt followed by success is clean too.
Tests: wrong → right passphrase leaves `error == null` for StegoQR, encrypted payload
and AirQR.

1. Keep the dialog open when the field is empty and show `errorStegoPassphraseEmpty`
   as the field's `errorText` (an AirQR variant if the field is the session code).
   Both the Unlock button and the keyboard "done" key go through one check.
2. New helper `contentTypeLabel(l10n, CodeContentType)` and
   `payloadTypeLabel(l10n, PayloadType)` that reuse the existing `labelHistoryType…`
   keys (already translated). `HistoryCard.typeLabel` keeps working. Use them in the
   PDF badge and "Detected Type". Wi-Fi badge: `nopass` → existing
   `labelCodeForgeWifiSecurityNone`; WPA / WEP stay as they are (protocol names,
   allowed as barcode protocol tokens).
3. First reproduce: a widget test that reads each button's semantics rect, and a
   `uiautomator dump` on the dev build in the emulator (not your phone). Then fix the
   real cause (likely candidates: the bottom bar's `Material`/`SafeArea` layout, or
   the button being excluded from or merged into a parent semantics node). The test
   stays as a guard.
4. Tapping a PDF item no longer pops the sheet; the result screen opens on top, and Back
   returns to the list. Close (X) and Save all still close it.
5. In `checkSuspiciousPatterns` add a new pattern `patternBrandLookalike`
   (severity high). For each host label, swap common look-alike characters
   (`1→l`, `0→o`, `3→e`, `5→s`, `rn→m`, `vv→w`) and compare with a short list of
   often-faked brands (PayPal, Google, Apple, Microsoft, Amazon, Facebook, Instagram,
   WhatsApp, Netflix, SBI, HDFC, ICICI, Paytm, PhonePe). Flag when the swapped label
   contains a brand that the raw label did not, or the label is one letter away from a
   brand name, and the host is not that brand's own domain. New AppMessageKey + ARB
   text in all 3 languages. Tests: `paypa1-secure-login.com` flagged; `paypal.com`,
   `www.google.com`, `apple.com` and ordinary sites not flagged.
   Expected result for the test link: about 25 % (high 50 + no-HTTPS 25).
6. Bottom bar labels may wrap to 2 lines (`maxLines: 2`, centred) instead of
   ellipsis. Add a widget test at 360 dp width in all 3 languages that fails on text
   overflow, and check other result-screen buttons in the same test; fix any found the
   same way.

## Changes agreed during work

- Issue 6: wrapping to 2 lines was not enough in Malayalam and Sanskrit. Agreed fix:
  the bottom Copy / Share buttons use short labels ("Copy", "Share", new keys in all
  3 languages); the card above already names the decoy content. The passphrase
  dialog title also wraps now instead of overflowing.
- Issue 3: Flutter widget tests show a real size and the button role, so the check
  moves to the device. Agreed: install the dev build (not prod) on one phone, read a
  `uiautomator dump`, then uninstall it.

## Not in this plan (noted only)

- PDF Save all builds `ScanRecord`s inside the widget (business logic in UI), and
  opening an item already saves it, so Save all can then save it twice. Worth a
  separate plan.

## Security impact

Adds one offline URL pattern check (no network, no new storage or permissions).
Clearing the error does not change any crypto code.

## Checks

`flutter gen-l10n`, `dart format .`, `flutter analyze` (0 issues), `flutter test`.
New Malayalam / Sanskrit strings flagged for native review in the change log.

# Review fixes: link safety gaps, broken actions, crash on share, UI polish

**Status:** completed

## Background

A full review of the app (code reading, `flutter analyze`, `flutter test`, and hands-on tests of a
dev profile build on a Redmi 9, Android 10, 32-bit ARM). Analyzer: no issues. Unit tests: 926 passed.

The problems below were found. Items marked **(seen on phone)** were confirmed on the device with
test QR images; the others were found by reading the code.

## Security impact

Touches link-safety checks (`url_safety_service.dart`), the Android platform folder
(`MainActivity.kt`: new native intents for contacts and calendar, safer handling of shared files),
and how secrets (Wi-Fi passwords, 2FA seeds) are shown on screen. No new permissions, no new
dependencies, no new network calls. The calendar change removes a network call (it used to open the
Google Calendar website with the event details).

---

## Part A — Must fix (safety and broken features)

### A1. Links with an "@" trick pass as safe **(seen on phone)**

- Issue: `https://paypal.com@example.net/login` really goes to `example.net`, but the app shows
  "No issues found". No check looks at the user-info part (the text before `@`). The lookalike-letter
  check also reads the wrong part: for `https://user:x@аpple.com` it checks `user`, not the host.
- Fix:
  - `checkSuspiciousPatterns`: add a new pattern `patternUserInfo` that fails when the URL has a
    user-info part (`uri.userInfo` is not empty, or an `@` appears in the authority).
  - `checkHomographAttacks`: take the host from the raw text correctly: cut off the user-info
    (after the last `@` in the authority), the port, and any `?` or `#`.
  - New message text in all three languages.

### A2. "Punycode Defense" is promised but not done **(seen on phone)**

- Issue: `https://xn--pple-43d.com` (a fake "apple.com" with a Cyrillic "а") shows "No issues
  found". The feature list says "Punycode Defense", but nothing decodes `xn--` names.
- Fix: add a small punycode decoder (RFC 3492, pure Dart, about 60 lines, no new package) in
  `lib/services/punycode.dart`. The homograph check decodes every `xn--` label, then runs the same
  lookalike and mixed-script checks on the decoded text. If a label cannot be decoded, the check
  fails with a "could not read this web address" message. The message shows the decoded name so the
  user sees what the address really says.

### A3. A late safety result can land on the wrong scan

- Issue: `ScanProvider.checkUrlSafety` has no guard. Scan link A, go back, scan link B: when A's
  slower checks finish, they overwrite B's verdict. Worst case: B is dangerous but shows A's "safe".
- Fix: keep a scan counter in `ScanProvider`. `setScanResult` and `clearScan` bump it;
  `checkUrlSafety` saves the value at start and drops its result if the value changed. Also reset
  `_domSandboxResult` when a new check starts.

### A4. "Save to Contacts" opens the phone dialer **(seen on phone)**

- Issue: the code builds an `intent:#Intent;...` link, which `url_launcher` cannot open. It then
  falls back to `tel:`, so the user gets a "Phone" chooser and the name and email are lost.
- Fix: add a `saveContact` method on a new native channel `in.sreerajp.qr_studio/actions` in
  `MainActivity.kt`. It opens Android's "new contact" screen (`ContactsContract.Intents.Insert`)
  with name, phone and email filled in. Works offline. Dart side: `PayloadActionService.saveContact`
  calls the channel; on failure the card shows the existing error message.

### A5. "Add to device calendar" opens a website, with wrong dates **(seen on phone)**

- Issue: the button opens the Google Calendar website in Chrome. This sends the event details to
  Google and needs a sign-in, while the label says "device calendar". The date text is also built
  wrong (`202612101000000Z` instead of `20261210T100000Z`).
- Fix: add `addCalendarEvent` to the same native channel. It opens the phone's calendar app
  (`Intent.ACTION_INSERT` with `CalendarContract.Events`) with title, start, end, location and
  notes. No network. Remove the website code.

### A6. The app crashes when another app shares a file it cannot read **(seen on phone)**

- Issue: sharing an image link the app has no right to read crashes the whole app
  (`SecurityException` inside the `receive_sharing_intent` plugin's `onNewIntent`). Any app can do
  this on purpose. Breaks hard rule 4 (never crash on bad input).
- Fix: in `MainActivity.kt`, before the plugin sees a `SEND` / `SEND_MULTIPLE` intent (in
  `onCreate` and `onNewIntent`), check each shared URI can be opened. Remove the ones that cannot,
  and log the reason (no content). If none are left, the app opens normally on the scanner screen.

### A7. Small crash guards

- `result_screen.dart` `_openUrl`: `Uri.parse` and `launchUrl` are not inside `try`. Use
  `Uri.tryParse`, catch errors, show the existing "could not open" message.
- `contact_action_card.dart`: move `Uri.parse('tel:…')` / `mailto:` inside the `try`.
- `payload_action_service.dart`: `openGoogleMaps` has no `try`. Wrap it, return `false` on error.
- `air_qr_screen.dart`, `ar_codevision_screen.dart`, `scanner_screen.dart`: torch and camera-switch
  buttons call `setState` after `await` with no `mounted` check (and AirQR has no `try`). Add both.

### A8. Secrets shown in plain text **(seen on phone)**

- Issue: the Wi-Fi card hides the password (••••), but the raw "Content" box right above it shows
  `P:secret123`. The History list shows it too. Same for 2FA seeds (`otpauth://…secret=…`).
- Fix: add `SecretMasker` in `lib/services/secret_masker.dart`: it replaces the Wi-Fi `P:` value and
  the `otpauth` `secret=` value with `••••`. Use it for the "Content" box on the result screen and
  the history card preview. Copy, share and export still use the real text (unchanged). The Wi-Fi
  card's own show/copy buttons stay as they are.

### A9. Onboarding promises checks the app does not have

- Issue: onboarding slide 1 says "TLD Entropy & Port Trap Analysis". There is no TLD or port check.
- Fix: add a real, simple port check to `checkSuspiciousPatterns` (`patternUnusualPort`: fails when
  the link names a port other than 80 / 443). Change the bullet to "Lookalike, @ and port checks"
  (and the same meaning in `ml` and `sa`).

---

## Part B — UI polish (seen on phone, 720 × 1600 screen)

### B1. Two verdict cards say the same thing
The result screen shows a green "No issues found" card and, lower down, an orange "Link security —
No issues detected" card. Orange is a warning colour. Fix: when no check failed, give the lower card
a neutral style and title it "Check details", so only the top card gives the verdict.

### B2. CodeForge subtitle is almost invisible
"Barcode & QR Studio" uses `onSurfaceVariant` (dark grey) on the blue app bar. Fix: use the app
bar's own text colour at 75% opacity.

### B3. Broken link shows an empty screen **(seen on phone)**
`http://[bad-host/path` shows "Detected type: URL" and then nothing. Fix: when the text looks like a
link but cannot be parsed, show a short card: "This link is broken and can't be opened."

### B4. "SANDBO…" label is cut off
On a 360 dp wide screen the preview bar's "SANDBOX" chip is cut. Fix: show only the shield icon
(with a tooltip) when the bar is narrow.

### B5. Link checks run one after another
`runAllChecks` waits for each of the 10 checks in turn. With online services on, this can take over a
minute on a slow network. Fix: run them together with `Future.wait`, keeping the same order of
results.

---

## Files to change

| File | Items |
|---|---|
| `lib/services/url_safety_service.dart` | A1, A2, A9, B5 |
| `lib/services/punycode.dart` (new) | A2 |
| `lib/services/secret_masker.dart` (new) | A8 |
| `lib/models/app_message.dart` | A1, A2, A9 (new message keys) |
| `lib/l10n/app_message_text.dart` | A1, A2, A9 |
| `lib/providers/scan_provider.dart` | A3 |
| `lib/services/payload_action_service.dart` | A4, A5, A7 |
| `android/app/src/main/kotlin/in/sreerajp/qr_studio/MainActivity.kt` | A4, A5, A6 |
| `lib/screens/result_screen.dart` | A7, A8, B1, B3 |
| `lib/screens/widgets/contact_action_card.dart` | A7 |
| `lib/screens/widgets/history_card.dart` | A8 |
| `lib/screens/widgets/dom_sandbox_preview_card.dart` | B4 |
| `lib/screens/air_qr_screen.dart`, `lib/screens/ar_codevision_screen.dart`, `lib/screens/scanner_screen.dart` | A7 |
| `lib/screens/code_forge_screen.dart` | B2 |
| `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` (+ `flutter gen-l10n`) | A1, A2, A9, B1, B3 |
| `test/services/url_safety_service_test.dart` | A1, A2, A9, B5 |
| `test/services/punycode_test.dart` (new), `test/services/secret_masker_test.dart` (new) | A2, A8 |
| `test/providers/scan_provider_test.dart` | A3 |
| `CHANGELOG.md` | summary |

Not changed: `docs/guidelines/` (read-only submodule), `native/zxing-cpp/`.

## Testing

1. `dart format .`, `flutter analyze` (must stay at zero), `flutter test`.
2. New unit tests: user-info links fail; homograph check finds the Cyrillic host behind `user@`;
   `xn--pple-43d.com` fails and shows `аpple.com`; plain `xn--` names of real non-Latin sites
   (all one script) pass; unusual port fails; late safety result is dropped; masker hides Wi-Fi and
   2FA secrets only.
3. Dev profile build on the same Redmi 9 (dev app only; the second Redmi with the prod app is not
   touched). Re-scan the 10 test QR images and check: A1, A2 now warn; Save to Contacts opens the
   new-contact screen; Add to calendar opens the phone calendar with the right date; sharing an
   unreadable file no longer crashes; Content box hides the Wi-Fi password; B1–B4 look right.
4. Check each new string in Malayalam and Sanskrit on the phone for fit. Translations will be
   flagged for native-reader review in the change log.
5. Stop Gradle daemons after each build.

## Out of scope (ideas for later)

- Showing a link's real host in big text above the full link on the result screen.
- A Malayalam / Sanskrit visual pass over every screen on the small phone.

# Change log: review fixes — link safety gaps, broken actions, crash on share, UI polish

Implements `plans/20261205_093235_review_fixes_link_safety_actions_ui.md` (Parts A and B).

## What changed

### Part A — safety and broken features

- **A1 — "@" trick.** `lib/services/url_safety_service.dart`:
  - New static helpers `rawAuthorityOf` and `rawHostOf`. `rawHostOf` returns the real host as
    written: it drops the user-info part (up to the last `@`), the port, and anything after
    `/`, `?`, `#` or `\`.
  - `checkSuspiciousPatterns` adds pattern `patternUserInfo` when the link has a user-info part.
  - `checkHomographAttacks` now reads the host through `rawHostOf`. Before, for
    `https://user:x@аpple.com` it checked `user`.
- **A2 — punycode.** New `lib/services/punycode.dart` (RFC 3492 decoder, pure Dart, no new
  package). `checkHomographAttacks` decodes every `xn--` label before the lookalike and
  mixed-alphabet checks. Broken punycode fails with the new message `homographPunycodeInvalid`.
  When lookalike letters are found, the result lists them (`а → a`), as before; this shows the
  trick better than the decoded name, which looks the same as the real one. When an encoded
  name mixes alphabets with no known lookalike, the new message `homographPunycode` shows the
  decoded name. `ӏ` (Cyrillic palochka, looks like `l`) was added to the lookalike list.
- **A2 (addition found in testing) — links with non-English letters were never checked.**
  `ScanProvider._checkIfUrl` used an ASCII-only pattern, so `https://аpple.com` and
  `https://bank@evil.example` were not treated as links at all: no safety checks ran. It now
  also accepts any `http(s)://` text with no spaces that `Uri.tryParse` reads with a host.
- **A3 — late results.** `lib/providers/scan_provider.dart`: a scan counter
  (`_scanGeneration`) goes up on `setScanResult` and `clearScan`. `checkUrlSafety` drops its
  result (and leaves the loading flag alone) if the counter changed while it ran.
  `setScanResult` now also resets the previous safety results and page preview.
- **A4 — Save to Contacts.** New native channel `in.sreerajp.qr_studio/actions` in
  `MainActivity.kt`. `saveContact` opens Android's "new contact" screen
  (`ContactsContract.Intents.Insert`) with name, up to 3 phones, up to 3 emails, company, job
  title and address. `PayloadActionService.saveContact` calls it.
- **A5 — Add to calendar.** Same channel, `addCalendarEvent`: opens the phone's calendar app
  (`Intent.ACTION_INSERT`, `CalendarContract.Events`) with title, start, end, all-day flag,
  location and notes. The Google Calendar website code was removed, so this no longer uses the
  network.
- **A5 (addition found in testing) — wrong event time.** `lib/services/payload_parser_service.dart`:
  a time ending in `Z` is UTC, but the parser read it as local time (a 10:00 UTC event showed
  as 10:00 India time, 5½ hours early). It now reads it as UTC and turns it into the phone's
  time zone. Also, "all day" now means "the start has no time part"; before, any event that
  started at 00:00 was marked all-day.
- **A6 — crash on share.** `MainActivity.kt`: `dropUnreadableSharedFiles` runs in `onCreate`
  and `onNewIntent` before the share plugin. For `SEND` / `SEND_MULTIPLE` it tries to open each
  shared file, removes the ones that cannot be opened, and removes all of them if the extras
  are broken. Nothing is logged.
- **A7 — crash guards.**
  - `result_screen.dart` `_openUrl`: `Uri.tryParse` plus `try`/`catch`; shows the existing
    "could not open" message on any failure.
  - `contact_action_card.dart`: `tel:` / `mailto:` links are built with `Uri(scheme:, path:)`
    inside the `try`, so odd characters cannot throw. The useless `canLaunchUrl` branch (both
    branches did the same thing) was removed.
  - `payload_action_service.dart`: `openGoogleMaps` is wrapped in `try`; `dialPhone` builds its
    link inside the `try`.
  - `air_qr_screen.dart` (torch, camera switch): `try`/`catch` and a `mounted` check.
    `ar_codevision_screen.dart` (torch) and `scanner_screen.dart` (camera switch): `mounted`
    check after `await`.
- **A8 — secrets on screen.** New `lib/services/secret_masker.dart`: hides the Wi-Fi `P:` value
  (first field or later, with `\;` escapes), the `otpauth` `secret=` value and the
  `otpauth-migration` `data=` value behind a fixed `••••••••`. Used for the "Content" box on the
  result screen and the History list preview. Copy, share and export still use the real text.
- **A9 — onboarding claim.** New pattern `patternUnusualPort` (http/https link that names a port
  other than 80 or 443). Onboarding bullet changed from "TLD Entropy & Port Trap Analysis" to
  "Lookalike, @ and port checks" (and the same meaning in `ml` and `sa`).

### Part B — UI polish

- **B1** `result_screen.dart`: when no check failed, the lower card uses the normal card colour,
  a neutral icon and the title "Check details", and no longer repeats "No issues detected".
  The red style for failed checks and the blue loading style are unchanged. The now-unused key
  `bodySafetyNoIssues` was removed from all three ARB files.
- **B2** `code_forge_screen.dart`: subtitle uses the app bar's text colour at 75% opacity.
- **B3** `result_screen.dart`: new `_buildBrokenLinkCard` when `ScanProvider.isBrokenLink`
  (text starts with `http(s)://` but is not a valid link).
- **B4** `dom_sandbox_preview_card.dart`: when the bar is narrower than 340 logical pixels, the
  "SANDBOXED" chip becomes a shield icon with the word as a tooltip.
- **B5** `UrlSafetyService.runAllChecks` runs the 10 checks with `Future.wait`, keeping the same
  order of results.

### Strings (`app_en.arb`, `app_ml.arb`, `app_sa.arb`, then `flutter gen-l10n`)

New keys: `labelPatternUserInfo`, `labelPatternUnusualPort`, `bodyHomographPunycode`,
`bodyHomographPunycodeInvalid`, `titleSafetyCheckDetails`, `bodyResultBrokenLink`.
Changed: `bodyOnboardingSlide1Bullet2`. Removed: `bodySafetyNoIssues`.
New message keys in `lib/models/app_message.dart` and their text in
`lib/l10n/app_message_text.dart`.

**Please have a native reader check these translations:**

| Key | Malayalam | Sanskrit |
|---|---|---|
| `labelPatternUserInfo` | @ യഥാർഥ സൈറ്റ് മറയ്ക്കുന്നു | @ सत्यजालस्थानं गूहति |
| `labelPatternUnusualPort` | അസാധാരണ പോർട്ട് | असामान्य-पोर्ट् |
| `bodyHomographPunycode` | മറഞ്ഞിരിക്കുന്ന രൂപസാദൃശ്യ അക്ഷരങ്ങൾ. ഈ വിലാസം യഥാർഥത്തിൽ ഇതാണ്: {host} | गूढाः समरूप-वर्णाः। अस्य सङ्केतस्य वास्तविकं रूपम्: {host} |
| `bodyHomographPunycodeInvalid` | ഈ വെബ് വിലാസം വായിക്കാനാകാത്ത രീതിയിൽ എൻകോഡ് ചെയ്തിരിക്കുന്നു | अयं जालसङ्केतः पठितुम् अशक्ये रूपे सङ्केतितः |
| `titleSafetyCheckDetails` | പരിശോധനാ വിശദാംശങ്ങൾ | परीक्षा-विवरणम् |
| `bodyResultBrokenLink` | ഈ ലിങ്ക് തകരാറിലാണ്; ഇത് പരിശോധിക്കാനോ തുറക്കാനോ കഴിയില്ല. | अयम् अनुबन्धः भग्नः; परीक्षितुम् उद्घाटयितुं वा न शक्यते। |
| `bodyOnboardingSlide1Bullet2` | രൂപസാദൃശ്യ, @, പോർട്ട് പരിശോധനകൾ | समरूप-@-पोर्ट-परीक्षणानि |

The label-length test (22 characters for `ml` / `sa`) and the Sanskrit Hindi-marker gate pass.

### Tests

- New: `test/services/punycode_test.dart`, `test/services/secret_masker_test.dart`,
  `test/providers/scan_provider_race_test.dart`.
- Added to `test/services/url_safety_service_test.dart`: user-info, port, `rawHostOf`, punycode
  and `runAllChecks` order.
- `test/services/payload_parser_service_test.dart`: the old test expected `09:00Z` to be read as
  9 AM local time (the bug). It now expects UTC turned into local time, plus two new tests
  (time without `Z`, and the all-day rule).

### Other

- `CHANGELOG.md`: entries under `[Unreleased]` → Fixed and Security.
- `lib/core/constants/build_date.g.dart` was rewritten by the build tooling (date only).

## Checks

- `dart format`: clean. `flutter analyze`: no issues.
- `flutter test`: 962 tests, all passed (926 before this change).
- Dev profile build (32-bit ARM) on a Redmi 9 (Android 10). Only the dev app was installed;
  the second test phone, which has the production app, was not touched.

| Test on the phone | Before | After |
|---|---|---|
| `https://paypal.com@example.net/login` | "No issues found" | "1 issue found — @ hides real site" |
| `https://xn--pple-43d.com/login` | "No issues found" | Flagged by the lookalike check |
| `https://аpple.com/login` (Cyrillic а) | Not treated as a link; no checks | Flagged by the lookalike check |
| `https://example.com:8443/pay` | — | Flagged: unusual port |
| Save to Contacts | Opened the dialer chooser | Opened the phone's new-contact screen (cancelled; nothing saved) |
| Add to calendar (`10:00Z` event) | Opened the Google Calendar website; the card showed 10:00 | Opened the phone's calendar app: 3:30–4:30 PM India time, which is correct (discarded; nothing saved) |
| Share of an unreadable image (app running, and cold start) | App closed | App opens normally on the scanner |
| Wi-Fi "Content" box and History | Password in clear | `P:••••••••` |
| `http://[bad-host/path` | Empty screen | "This link is broken and can't be checked or opened." |
| CodeForge subtitle | Almost invisible | Readable |
| Preview bar on a 720 px wide screen | "SANDBO…" cut off | Shield icon |
| `https://example.com/` details card | Orange, "No issues detected" again | Neutral "Check details" card |

## Not tested on the phone

- **A real share from the Gallery app.** MIUI's Gallery showed a privacy-settings prompt
  first, and accepting it would have changed a phone setting, so the share was not completed.
  The new code only removes files that cannot be opened; readable files pass through unchanged.
- **The filled-in fields of the new-contact screen.** The phone first asked which account to
  save to; picking one could set a default account, so it was cancelled at that point.
- **Malayalam and Sanskrit screens.** Covered by the length and parity tests only.

## Notes for later (not done)

- The lookalike message reads "a → a" for a Cyrillic `а`, because both letters look the
  same. Naming the alphabet (for example "Cyrillic а → Latin a") would make it clear. This is
  the existing message format; it was not changed here.

- The "Detected Type" card shows raw internal names such as `URL`, `WIFI` and `CALENDAREVENT`,
  in English only. These should come from the ARB files.
- `PayloadActionService.openWifiSettings` uses an `intent:` link, which `url_launcher` cannot
  open (the same problem as the old Save to Contacts). It is only a fallback, after the native
  Wi-Fi call fails.
- Calendar `DTSTART;TZID=…:` lines (time in a named time zone) are still not read.

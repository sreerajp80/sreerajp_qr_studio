# History list: compact readable rows, localized type names, and real safety scores

**Status:** completed

## Background

The app UI was checked on a Redmi 9A (Android 10, 720×1600, 360 dp wide) with the dev build.
Most screens look fine. The History list was the one screen with real problems. Reading the code
then showed that one of them is a bug, not only a looks problem.

## The issues

1. **Every camera-scanned link is saved with safety score 100 (bug).**
   `scanner_screen.dart` `_processSingleBarcode` saves the History record first and starts
   `checkUrlSafety` afterwards. `ScanProvider.createScanRecord` only works out a score when
   `_safetyChecks` is filled, which is never true at save time. So a lookalike link such as
   `https://xn--pple-43d.com/login` is stored as fully safe, and History never shows a risk badge
   for it. (Batch scan already works out the score correctly.) This applies to every single-scan
   path: camera, gallery, clipboard and PDF all go through `_processSingleBarcode`.
2. **The type badge is not localized.** `history_card.dart` shows `record.barcodeFormat.toUpperCase()`.
   That column holds a `CodeContentType` enum name (for example `calendarEvent`), so the user sees
   `CALENDAREVENT`, in English, in every language. This breaks the localization rule.
3. **Wrong icon for some types.** The card's icon and color switch uses `event`, but new records
   store `calendar` (the `PayloadType` name). `idCard` is missing too. Both fall back to a plain
   grey document icon.
4. **The row shows raw barcode text.** For example `BEGIN:VEVENT / SUMMARY:Test Meeting` instead
   of "Test Meeting". The useful part is hard to find.
5. **Rows are tall.** Each card is about 115 dp, so only about 3.5 scans fit on the screen.
6. **Hard-coded text.** `history_screen.dart` shows `'⭐ ${count} Starred'`, a raw English
   literal with an emoji.

## Files to change

| File | Change |
| ---- | ------ |
| `lib/services/history_display_service.dart` (new, services layer) | Pure function that picks a short title for a record |
| `lib/providers/scan_provider.dart` | Move the score maths into one getter; `checkUrlSafety` returns the score (or `null` if a newer scan replaced it) |
| `lib/providers/history_provider.dart` | New `updateSafetyScore(id, score, isSafeUrl)` |
| `lib/services/history_database_service.dart` | New `updateSafety(...)`: writes `safetyScore`, re-encrypts `metadata` |
| `lib/screens/scanner_screen.dart` | After `checkUrlSafety` finishes, update the saved record's score |
| `lib/screens/widgets/history_card.dart` | New compact row layout (see below) |
| `lib/screens/history_screen.dart` | Day headers in the list; localized "starred" count |
| `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` | New keys (see below); then `flutter gen-l10n` |
| `test/services/history_display_service_test.dart` (new) | Title rules |
| `test/screens/widgets/history_card_test.dart` (new) | Row shows title, localized type, risk badge |
| `test/providers/scan_provider_test.dart`, `test/providers/history_provider_test.dart` | Score is returned and saved |
| `test/services/history_database_service_test.dart` | `updateSafety` writes the score and keeps `metadata` encrypted |
| `test/screens/history_screen_test.dart` | Day headers, starred count text |

## The fix

### A. Save the real safety score (issue 1)

- `ScanProvider`: move the score maths (passed checks ÷ all checks × 100) into a getter
  `currentSafetyScore`. `createScanRecord` uses the same getter, so nothing changes there.
- `checkUrlSafety` returns `Future<int?>`: the score when the checks finish, or `null` when a newer
  scan took over (the existing `_scanGeneration` guard). If the checks throw, it returns `0`,
  because `_isSafeUrl` is already set to `false` in that case.
- `_processSingleBarcode`: keep saving the record at once (so History is never empty if the user
  leaves early). When `checkUrlSafety` returns a score, call
  `historyProvider.updateSafetyScore(record.id, score, isSafeUrl)`. This runs as a background
  future; the screen does not wait for it.
- `HistoryDatabaseService.updateSafety`: writes the new `safetyScore` and the updated `metadata`
  (`isSafeUrl`). `metadata` is an encrypted column, so it goes through `_encryptString`, the same
  way `updateNotes` does.
- **Known gap:** the "check again" button on the result screen does not update History. That screen
  does not know the record id. I'll leave it out of this change and note it in the change log.

### B. Readable title for each row (issue 4)

New `HistoryDisplayService.titleFor(ScanRecord)` (services layer, no `BuildContext`, no UI text).
It parses `rawContent` with the existing `PayloadParserService` and returns:

| Type | Title |
| ---- | ----- |
| Link | host + path, `https://` removed. **The host is kept in its ASCII form** (`xn--pple-43d.com`), never decoded to Unicode. A decoded lookalike would read as `apple.com`, which is the attack itself. (My earlier mock showed the decoded form. That was wrong, and this plan corrects it.) |
| Wi-Fi | network name (SSID). The password is never shown. |
| Contact | person's name, else organization |
| Calendar | event summary |
| Location | label or query, else the coordinates |
| Payment | payee name, else payee address |
| 2FA (TOTP) | issuer and account name. The secret is never shown. |
| Email / Phone / SMS | address or number |
| Anything else, or a parse failure | `null` → the card falls back to today's text: `SecretMasker.maskForDisplay(rawContent)`, one line |

StegoQR or encrypted records also use the fallback, so nothing secret is decoded for the list.
Any error inside the service returns `null`. A bad record never crashes the list (hard rule 4).

### C. New compact row (issues 2, 3, 5)

```
[icon]  Test Meeting                         ☆  ⋮
        Calendar event · 10:05 AM
        📝 note text (only if there is a note)
```

- **Leading icon:** the type icon in a tinted square (as now). If the score is below 50 it becomes a
  red warning icon; if it is 50–99, an amber one.
- **Line 1:** the title from B, one line, ellipsis at the end.
- **Line 2:** localized type name · time only (the date moves to the day header). If the score is
  below 100, the existing `labelHistoryScoreBadge` chip comes first, in red or amber.
  Small icons (with `Semantics` labels) show "from screen" and "has location" instead of the chips.
- **Line 3:** the note, one line, only when there is a note.
- **Trailing:** the star and the ⋮ menu both stay. My mock dropped the ⋮ for a long-press, but a
  long-press is hidden from most users and harder for TalkBack users, so I now think keeping it is
  better.
- **Card style:** flat rows with a thin divider inside the list, instead of separate raised cards.
  Target row height is about 64–72 dp, so about 6 rows fit on a 360 dp phone.
- **Icon fix:** the icon and color switch also accepts `calendar` (new records) and `event` (old
  records), and adds `idcard`.

### D. Day headers (issue 5)

In `history_screen.dart` the list builder adds a small header whenever the date changes from the
row above: "Today", "Yesterday", or the date in the user's locale (`DateFormat.yMMMd` through
`formattingLocale`). Headers are not separate list items in the provider. They are only drawn by the
screen, so filters, search and the record count keep working as now.

### E. Localized starred count (issue 6)

Replace `'⭐ ${count} Starred'` with a new key `labelHistoryStarredCount` (with a plural form) and a
star `Icon`.

### New ARB keys (all three languages, with `@key` descriptions in `app_en.arb`)

- Type names, singular, at most 20 characters in English and 22 in ml/sa:
  `labelHistoryTypeUrl` "Link", `labelHistoryTypeWifi` "Wi-Fi", `labelHistoryTypeContact` "Contact",
  `labelHistoryTypeGeo` "Location", `labelHistoryTypeCalendar` "Calendar event",
  `labelHistoryTypePayment` "Payment", `labelHistoryTypeTotp` "2FA code",
  `labelHistoryTypeEmail` "Email", `labelHistoryTypePhone` "Phone", `labelHistoryTypeSms` "SMS",
  `labelHistoryTypeAppLink` "App link", `labelHistoryTypeProduct` "Product",
  `labelHistoryTypeIsbn` "Book (ISBN)", `labelHistoryTypeIdCard` "ID card",
  `labelHistoryTypeBarcode` "Barcode", `labelHistoryTypeText` "Text".
- `labelHistoryToday` "Today", `labelHistoryYesterday` "Yesterday".
- `labelHistoryStarredCount` "{count} starred" (plural).

I'll write the Malayalam and Sanskrit text by the language pack rules. Sanskrit must pass the Hindi
check. Any word I'm unsure of goes in the change log for a native reader to check.

The existing plural filter keys (`labelHistoryFilterUrls` "URLs" …) are not reused, because a single
row needs the singular form.

## What does not change

- The database schema and the stored values (`barcodeFormat`, `category`) stay the same. No
  migration is needed, and old backups still restore.
- CSV/JSON/PDF export is unchanged.
- The detail sheet, filters and search are unchanged.

## Security impact

Touches storage: a new update of the `safetyScore` column and the encrypted `metadata` column,
through the same encryption path as `updateNotes`. The main effect is safer: risky links now show a
risk badge in History. The list never shows Wi-Fi passwords, 2FA secrets or decoded lookalike
hostnames. No new permissions, no new dependencies, no new network calls.

## Checks after the change

- `dart format .`, `flutter analyze` (zero issues), `flutter test` (all pass, including the ARB
  parity and Hindi-marker tests).
- Phone check on the Redmi needs a new dev build installed on the phone. I'll ask before
  installing anything.

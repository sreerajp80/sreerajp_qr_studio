# Change log: History list redesign and real safety scores

Implements plan: [plans/20261205_142618_history_list_redesign.md](../plans/20261205_142618_history_list_redesign.md)

## What changed

### 1. Real safety score saved to History (bug fix)

- `lib/providers/scan_provider.dart`: the score maths now lives in one getter,
  `currentSafetyScore`. `checkUrlSafety` now returns `Future<int?>`. It gives back the score when the
  checks finish, `0` when they throw, and `null` when the code is not a link or a newer scan took
  over.
- `lib/services/history_database_service.dart`: new `updateSafety(id, score, metadata)`. The score
  is kept within 0–100 and `metadata` is encrypted, the same way as in `updateNotes`.
- `lib/providers/history_provider.dart`: new `updateSafetyScore(record, score, isSafeUrl)`. It adds
  `isSafeUrl` to the record's metadata and reloads the list.
- `lib/screens/scanner_screen.dart`: `_processSingleBarcode` still saves the record at once. When
  the link checks finish, it waits for that save, then stores the real score. `isSafeUrl` is read
  before that wait, so a newer scan cannot change it.

### 2. Readable titles

- New `lib/services/history_display_service.dart` (services layer).
  `HistoryDisplayService.titleFor(record)` returns:
  - for a link: host + path + query, without `https://` or a `user@` part;
  - for a Wi-Fi code: the network name;
  - for a contact: the name, or else the organization;
  - for a calendar code: the event summary;
  - for a location: the label, the query, or the coordinates;
  - for a payment: the payee;
  - for a 2FA code: the issuer and account;
  - for an email, phone or SMS code: the address or number;
  - otherwise `null`.

  On `null` the row shows the masked raw text, as before. Passwords and 2FA secrets are never
  returned. Encrypted (StegoQR) records are not parsed. Any error returns `null`.

### 3. Compact History row

- `lib/screens/widgets/history_card.dart`: the raised card is now a flat row.
  - **Line 1:** the title.
  - **Line 2:** a risk badge when the score is below 100, then the localized type and the time,
    then small "from screen" and "location" icons.
  - **Line 3:** the note, only when there is one.
  - **Right side:** the star and the ⋮ menu stay.
  - **Leading icon:** turns into a red or amber warning icon for a risky link.
  - The icon and color now also cover `calendar` (new records), `idcard` and `air_qr`.
    `event` still works for old records.

### 4. Day headers and starred count

- `lib/screens/history_screen.dart`: a "Today" / "Yesterday" / date header appears when the day
  changes, and there is a thin divider between rows. The hard-coded `'⭐ N Starred'` text is now a
  star icon plus `labelHistoryStarredCount`.

### 5. Localization

- New keys in `app_en.arb`, `app_ml.arb` and `app_sa.arb`, with `@` descriptions in English:
  - 16 type names: `labelHistoryType…`;
  - `labelHistoryToday` and `labelHistoryYesterday`;
  - `labelHistoryStarredCount`;
  - `bodyHistoryRowMeta` ("{type} · {time}").

  `flutter gen-l10n` was run.
- `test/l10n/l10n_parity_test.dart`: `bodyHistoryRowMeta` is on the "same as English" allow list.
  It is only placeholders and a dot, like `bodyHistoryTimestamp`.

### 6. Tests

- New `test/services/history_display_service_test.dart` and
  `test/screens/widgets/history_card_test.dart`.
- Added tests in:
  - `test/providers/scan_provider_race_test.dart`;
  - `test/providers/history_provider_test.dart`;
  - `test/services/history_database_service_test.dart` (includes "metadata stays encrypted");
  - `test/screens/history_screen_test.dart` (day headers, starred count in all three languages).

## Small differences from the plan

- `HistoryProvider.updateSafetyScore` takes the whole `ScanRecord` instead of only its id. This lets
  it keep the record's other metadata (such as `isStego`), even when the record is filtered out of
  the current list.
- The new score tests are in `scan_provider_race_test.dart` instead of `scan_provider_test.dart`.
  That file already has the fake safety service they need.
- `labelHistoryStarredCount` has no plural form. "{count} starred" reads the same for 1 and for many
  in all three languages.
- A link whose host is already Unicode in the scanned text (`https://аpple.com/`) is not shortened.
  It is shown as scanned, with `https://`. The service has no punycode encoder, so it cannot show
  the ASCII form for these links. It never decodes `xn--` hosts.
- An extra key, `bodyHistoryRowMeta`, was added so the "type · time" line comes from the ARB files
  and not from a string built in the widget.

## Checks

- `dart format .`: no changes needed.
- `flutter analyze`: no issues.
- `flutter test`: 993 tests, all passed.
- Phone check not done yet. It needs a new dev build installed on the phone, which needs the
  user's OK first.

## Known gaps (not in this change)

- The result screen's "check again" button does not update History, because that screen does not
  know the record id.
- If the app is closed before the link checks finish, the record keeps score 100.
- `air_qr_provider.dart` saves English `notes` and `locationTag` text into AirQR records. This is
  older code and not part of this plan.

## For native-reader review

Please ask a native reader to check these new translations:

- **Malayalam:**
  - `labelHistoryTypeGeo` "സ്ഥലം"
  - `labelHistoryTypeTotp` "2FA കോഡ്"
  - `labelHistoryTypeSms` "എസ്എംഎസ്"
- **Sanskrit:**
  - `labelHistoryTypeUrl` "सङ्केतः"
  - `labelHistoryTypePayment` "धनप्रेषणम्"
  - `labelHistoryTypeTotp` "द्विघटक-सङ्केतः"
  - `labelHistoryTypeSms` "लघुसन्देशः"
  - `labelHistoryTypeAppLink` "अनुप्रयोगसेतुः"
  - `labelHistoryTypeText` "लेखः"
  - `labelHistoryYesterday` "ह्यः"
  - `labelHistoryStarredCount` "{count} तारकाङ्कितानि"

The Sanskrit file has no Hindi marker words.

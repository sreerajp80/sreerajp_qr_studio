# Change log: fix "Connect to Wi-Fi" and tell the user when extra shared files are skipped

Implements plan: `plans/20261210_202121_wifi_connect_and_share_extra_files.md`

## What was wrong

- On Android 11 and newer, the system "Add networks" screen was opened with
  `startActivity` and `FLAG_ACTIVITY_NEW_TASK`. Android needs this screen to be opened
  for a result, so Settings closed at once and no network was added.
- The app reported success right away, and also when it only opened Wi-Fi Settings.
- WEP networks were passed as WPA2 passwords, which cannot work.
- When several files were shared, all but the first were dropped with no message.

## What changed

### Native — `android/app/src/main/kotlin/in/sreerajp/qr_studio/MainActivity.kt`

- New `addWifiNetworksLauncher` (`registerForActivityResult` with
  `StartActivityForResult`). The "Add networks" screen is now launched through it,
  without `FLAG_ACTIVITY_NEW_TASK`.
- The Flutter call result is kept in `pendingWifiResult` and answered when the user
  closes the screen. `addNetworksStatus` reads the result:
  `RESULT_CANCELED` → `cancelled`; success or "already exists" → `saved`; otherwise
  `failed`. If `RESULT_OK` comes with no result list, it is treated as `saved`.
- The channel now returns a String status (`saved`, `suggested`, `cancelled`,
  `unsupported`, `failed`) instead of a bool.
- Android 10: `addNetworkSuggestions` success (or duplicate) → `suggested`.
- Android 9 and lower: same `WifiConfiguration` code, now answers `saved` / `failed`.
- WEP on Android 10+ → `unsupported`. A bad passphrase length
  (`IllegalArgumentException`) → `failed`. A second request while one is open, or a
  phone without the "Add networks" screen → `failed`.
- Errors no longer send the exception text to Dart (it could hold network details).
  The password is never logged.

### Model — `lib/models/wifi_connect_result.dart` (new)

Enum `WifiConnectResult`: `saved`, `suggested`, `cancelled`, `openedSettings`, `failed`.

### Service — `lib/services/payload_action_service.dart`

`connectToWifi` returns `Future<WifiConnectResult>`. `failed`, `unsupported`, unknown
values and platform errors open Wi-Fi Settings → `openedSettings`, or `failed` if
Settings cannot open.

### Widget — `lib/screens/widgets/wifi_action_card.dart`

New `_connect` method shows one message that matches the result:

| Result | Message |
| ------ | ------- |
| `saved` | `bodyWifiSaved` |
| `suggested` | `bodyWifiSuggested` |
| `cancelled` | `bodyWifiCancelled` |
| `openedSettings` / `failed`, with a password | password copied, `bodyWifiOpenSettings` |
| `openedSettings` / `failed`, no password | `errorWifiConnectFailed` |

**Small change from the plan:** the plan had `errorWifiConnectFailed` say "The password
was copied". Copying only makes sense when there is a password, and the existing
`bodyWifiOpenSettings` already says "Password copied…". So the password case uses
`bodyWifiOpenSettings` (password copied without a second message, so it is not hidden),
and `errorWifiConnectFailed` is used only for networks without a password. Its English
text is now "Could not add this network. Connect from Wi-Fi Settings."

### Share — `lib/screens/scanner_screen.dart`

`_handleSharedFiles` shows a floating SnackBar `bodySharedOnlyFirstScanned` when more
than one file is shared. Scanning is unchanged. The later scan messages are queued with
`showSnackBar`, not hidden, so this message stays visible.

### Text — `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb`, `lib/l10n/gen/*`

- Added: `bodyWifiSaved`, `bodyWifiSuggested`, `bodyWifiCancelled`,
  `errorWifiConnectFailed`, `bodySharedOnlyFirstScanned` (with `@key` descriptions).
- Removed: `bodyWifiConnectSuccess`.
- Ran `flutter gen-l10n`.

### Tests

- `test/services/payload_action_service_test.dart`: Wi-Fi group updated for the String
  status. It covers saved / suggested / cancelled (Settings not opened), failed /
  unsupported / unknown / null (Settings opened), Settings that cannot open (`failed`),
  and a platform exception.
- `test/screens/widgets/payload_action_cards_test.dart`: new tests tap "Connect to
  Wi-Fi" and check the cancelled and saved messages.

## Checks

- `dart format`: clean.
- `flutter analyze`: no issues.
- `flutter test`: all 1015 tests passed.
- `tool/check_sanskrit_hindi_markers.sh`: passed.
- **Not yet done:** the Kotlin change has not been compiled by a Gradle build yet, and it
  has not been tested on a phone. The user will build the dev flavor and check: the
  "Save this network?" sheet appears; Save and Cancel show the right messages; sharing
  two images shows the "only the first" message.

## For native-reader review

Please have a native reader check these new translations:

- Malayalam (`app_ml.arb`): `bodyWifiSaved`, `bodyWifiSuggested`, `bodyWifiCancelled`,
  `errorWifiConnectFailed`, `bodySharedOnlyFirstScanned`.
- Sanskrit (`app_sa.arb`): the same five keys. Watch in particular `bodyWifiSaved`
  ("संजालस्य परिधौ दूरवाणी स्वयं संयुज्यते") and `bodySharedOnlyFirstScanned`
  ("प्रेषितासु {count} सञ्चिकासु प्रथमा एव अन्वीक्षिता"). `संजाल` follows the spelling
  already used in this file.

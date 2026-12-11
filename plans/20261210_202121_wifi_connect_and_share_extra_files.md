# Fix "Connect to Wi-Fi" and tell the user when extra shared files are skipped

**Status:** completed

**Security impact:** Touches the Android platform folder (`MainActivity.kt`). No new
permissions, no new dependencies, no network or storage change. The Wi-Fi password is
still passed only to the Android system screen and is never logged. The existing
`ACCESS_WIFI_STATE` and `CHANGE_WIFI_STATE` permissions stay as they are.

---

## 1. The issues

### 1.1 "Connect to Wi-Fi" does nothing (main bug)

On Android 11 and newer, `connectToWifi` in `MainActivity.kt` opens the system
"Add networks" screen (`Settings.ACTION_WIFI_ADD_NETWORKS`) like this:

- It calls `startActivity(...)` and adds `FLAG_ACTIVITY_NEW_TASK`.
- Android requires this screen to be opened **for a result**
  (`startActivityForResult`). The Settings app checks which app opened it. When it is
  not opened for a result, or `NEW_TASK` is set, Settings cannot see the caller and
  closes at once. The user sees nothing, and no network is added.

### 1.2 The app says "success" even when nothing happened

- Native code returns `true` straight after starting the screen, without waiting for
  the user's answer.
- In `PayloadActionService.connectToWifi`, if the native call fails, the fallback
  `openWifiSettings()` also returns `true` when Wi-Fi Settings opens.
- The card then shows "Connection requested for {ssid}" in every case. So the user
  gets a success message for a network that was never added.

### 1.3 WEP networks are sent as WPA2

On Android 10 and newer, `WifiNetworkSuggestion` cannot add WEP networks. The current
code passes a WEP key as a WPA2 passphrase, which can never work.

### 1.4 Bad WPA passwords end as an error with no clear message

A WPA2/WPA3 passphrase must be 8 to 63 characters. A shorter or longer one makes the
Android builder throw an exception. Today this falls through to the generic fallback.

### 1.5 Extra shared files are dropped without a message

`ScannerScreen._handleSharedFiles` scans `files.first` and silently ignores the rest.
Scanning one file is the intended design, but the user is not told.

---

## 2. The plan

### 2.1 Native side — `MainActivity.kt` (platform layer)

1. Register an activity-result launcher once, as a class property:
   `registerForActivityResult(ActivityResultContracts.StartActivityForResult())`.
   (`MainActivity` is a `FlutterFragmentActivity`, so this API is available. It uses
   `startActivityForResult` underneath, so Settings can see the caller.)
2. Android 11+ path: build the same `WifiNetworkSuggestion` list, put it in the
   `ACTION_WIFI_ADD_NETWORKS` intent **without** `FLAG_ACTIVITY_NEW_TASK`, and launch it
   with the launcher. Keep the Flutter `MethodChannel.Result` in a field and answer it
   only when the result comes back:
   - `RESULT_OK` and the per-network result is `ADD_WIFI_RESULT_SUCCESS` or
     `ADD_WIFI_RESULT_ALREADY_EXISTS` → `"saved"`.
   - `RESULT_OK` with `ADD_WIFI_RESULT_ADD_OR_UPDATE_FAILED` → `"failed"`.
   - `RESULT_CANCELED` → `"cancelled"`.
   - If a second request comes while one is still open → answer it `"failed"` at once.
   - `ActivityNotFoundException` (some phone makers remove this screen) → `"failed"`.
3. Android 10 path: `addNetworkSuggestions` success → `"suggested"` (Android connects
   later, after the user allows it from a system notification); otherwise `"failed"`.
4. Android 9 and lower path: keep the current `WifiConfiguration` code. Success →
   `"saved"`, failure → `"failed"`.
5. WEP on Android 10+ → `"unsupported"` without calling Android.
6. Catch `IllegalArgumentException` from the builder (bad passphrase length) →
   `"failed"`.
7. The channel now returns a **String** status instead of a bool. Never log the
   password.

### 2.2 Model — new file `lib/models/wifi_connect_result.dart` (models layer)

A small enum: `saved`, `suggested`, `cancelled`, `openedSettings`, `failed`.

### 2.3 Service — `lib/services/payload_action_service.dart` (services layer)

`connectToWifi` returns `Future<WifiConnectResult>` instead of `Future<bool>`:

- `"saved"` → `saved`; `"suggested"` → `suggested`; `"cancelled"` → `cancelled`.
- `"failed"`, `"unsupported"`, an unknown value, or a `PlatformException` → open Wi-Fi
  Settings with the existing `openWifiSettings()`. If it opens → `openedSettings`,
  else → `failed`.

### 2.4 Widget — `lib/screens/widgets/wifi_action_card.dart` (screens layer)

Show a message that matches what really happened:

| Result           | Message                                                      | Copy password? |
| ---------------- | ------------------------------------------------------------ | -------------- |
| `saved`          | new `bodyWifiSaved`                                          | no             |
| `suggested`      | new `bodyWifiSuggested`                                      | no             |
| `cancelled`      | new `bodyWifiCancelled`                                      | no             |
| `openedSettings` | existing `bodyWifiOpenSettings`                              | yes            |
| `failed`         | new `errorWifiConnectFailed`                                 | yes            |

The old `bodyWifiConnectSuccess` key is no longer used and will be removed from all
three ARB files.

### 2.5 Share — `lib/screens/scanner_screen.dart` (screens layer)

In `_handleSharedFiles`, when `files.length > 1`, show a short floating SnackBar with
new `bodySharedOnlyFirstScanned` (for example "Only the first of 3 shared files was
scanned."). Scanning behaviour does not change. During implementation, check that this
message is not hidden at once by a later `hideCurrentSnackBar()` in the scan flow; if
it is, show it after the scan result instead.

### 2.6 Text — `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb`

New keys (English shown; real Malayalam and Sanskrit translations in the other two
files, following the language pack; each with an `@key` description in `app_en.arb`):

- `bodyWifiSaved`: "{ssid} saved. Your phone will connect when the network is in range."
- `bodyWifiSuggested`: "{ssid} was suggested to Android. Allow it from the notification to connect."
- `bodyWifiCancelled`: "Network was not saved."
- `errorWifiConnectFailed`: "Could not add this network. The password was copied; connect from Wi-Fi Settings."
- `bodySharedOnlyFirstScanned`: "Only the first of {count} shared files was scanned."

Remove: `bodyWifiConnectSuccess`. Then run `flutter gen-l10n`.

### 2.7 Tests

- `test/services/payload_action_service_test.dart`: update the Wi-Fi group for the
  String status. Cases: `"saved"` → `saved`; `"cancelled"` → `cancelled`;
  `"suggested"` → `suggested`; `"unsupported"` and a `PlatformException` → Wi-Fi
  Settings is opened (mock `url_launcher`) → `openedSettings`; settings cannot open →
  `failed`. Keep the "correct parameters" check.
- `test/screens/widgets/payload_action_cards_test.dart`: add a test that taps
  "Connect to Wi-Fi" with the channel mocked to `"cancelled"` and checks the cancelled
  message is shown (and that no success message is shown).
- ARB parity tests must still pass.
- Run `dart format .`, `flutter analyze`, `flutter test`.

### 2.8 Manual check on a phone (by the user)

Build and install the **dev** flavor. Scan a Wi-Fi QR and tap Connect. Expect the
system "Save this network?" sheet. Try Save and Cancel and check the messages. Share
two images and check the "only the first" message. (Claude will not install on the
phone without asking.)

---

## 3. Files to change

| File | Change |
| ---- | ------ |
| `android/app/src/main/kotlin/in/sreerajp/qr_studio/MainActivity.kt` | Open "Add networks" for a result; return a String status; WEP and bad-passphrase handling |
| `lib/models/wifi_connect_result.dart` | **New** enum |
| `lib/services/payload_action_service.dart` | `connectToWifi` returns `WifiConnectResult`; honest fallback |
| `lib/screens/widgets/wifi_action_card.dart` | Message per result |
| `lib/screens/scanner_screen.dart` | Message when more than one file is shared |
| `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` | 5 new keys, 1 removed |
| `lib/l10n/gen/*` | Regenerated by `flutter gen-l10n` |
| `test/services/payload_action_service_test.dart` | Updated Wi-Fi tests |
| `test/screens/widgets/payload_action_cards_test.dart` | New cancelled-message test |

## 4. Out of scope

- "Open with" support for images (by design: share only).
- Scanning more than one shared file.
- The welcome screens on first share (normal first-run behaviour).

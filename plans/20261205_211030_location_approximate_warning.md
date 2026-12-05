# Use approximate location with a warning in CodeForge

**Status:** completed

## The issue

On Android 12 and newer, the location dialog lets the user choose **Precise** or
**Approximate**. CodeForge's "Use My Location" button does not handle "Approximate"
correctly today.

- `LocationService` asks with `Permission.location.request()` from `permission_handler`.
- That package asks for both `ACCESS_COARSE_LOCATION` and `ACCESS_FINE_LOCATION`. When it
  folds the two answers into one status, the last answer wins, and the fine-location answer
  comes last (`permission_handler_android` 14.1.1, `PermissionManager.onRequestPermissionsResult`
  and `PermissionUtils.getManifestNames`).
- So if the user picks **Approximate**, fine location is refused, the status comes back
  `denied`, and the app shows "Location permission denied", even though the user did allow a
  location. This is confusing.

This comes from reading the plugin source; it has not been tried on a device yet.

Decision (from the user): when only approximate location is allowed, **use it, and warn the
user** that the place may be a few kilometres off.

## The fix

1. **Ask for permission through `geolocator`, not `permission_handler`** (service layer).
   `geolocator` asks for the same two permissions in one dialog. It reports "allowed" when
   *either* one is granted. Then `Geolocator.getLocationAccuracy()` tells us `precise` or
   `reduced`.
   - New flow: `checkPermission()`; if `denied`, `requestPermission()`; if the result is
     `whileInUse` or `always`, read the accuracy; `denied` or `deniedForever` gives
     `permissionDenied` as before.
   - The `LocationPermissionRequest` test hook now returns a `LocationAccess` value
     (`denied`, `approximate`, `precise`) instead of a `bool`.
   - Position reading stays the same (`LocationAccuracy.high`, 15 s limit). With approximate
     access, Android just gives the rough position.
2. **Model** (`models` layer): add the `LocationAccess` enum to `location_result.dart`, and add
   `isApproximate` (default `false`) to `LocationResult.success`. The status stays `success`,
   so the provider still fills the latitude and longitude fields, with no change there.
3. **Screen** (`screens` layer): after a successful lookup with `isApproximate == true`, fill
   the fields as now **and** show a floating SnackBar with the warning text (shown a little
   longer than the default, about 6 seconds, as it is a long message).
4. **Strings**: one new key, `helpCodeForgeGeoApproximate`, in all three ARB files, plus its
   `@` description in `app_en.arb`. Run `flutter gen-l10n`.
   - en: "Only approximate location was allowed, so this place may be a few kilometres off.
     Check the numbers, or allow precise location in your phone settings."
   - ml: "ഏകദേശ ലൊക്കേഷൻ മാത്രമേ അനുവദിച്ചിട്ടുള്ളൂ, അതിനാൽ ഈ സ്ഥലം ഏതാനും കിലോമീറ്റർ
     മാറിയിരിക്കാം. നമ്പറുകൾ പരിശോധിക്കുക, അല്ലെങ്കിൽ ഫോൺ ക്രമീകരണങ്ങളിൽ കൃത്യമായ
     ലൊക്കേഷൻ അനുവദിക്കുക."
   - sa: "केवलम् अनुमानितं स्थानम् अनुज्ञातम्, अतः एतत् स्थानं कतिपयैः किलोमीटरैः भिन्नं
     स्यात्। अङ्कान् परीक्षस्व, अथवा दूरभाषस्य विन्यासेषु यथार्थं स्थानम् अनुजानीहि।"
   - The `help…` prefix is used because the text is long (engineering standard §8.6).
   - Malayalam and Sanskrit will be flagged for native-reader review in the change log.
5. **Tests**
   - `test/services/location_service_test.dart`: update the four tests for the new hook type;
     add "approximate access returns success with `isApproximate` true" and "precise access
     returns `isApproximate` false".
   - `test/screens/code_forge_screen_test.dart`: add "approximate result fills the fields and
     shows the warning"; check the precise case shows no warning.
6. **Docs**: in `docs/security.md` §permissions table (location row), add that an approximate
   grant is used with a warning.

`permission_handler` stays in `pubspec.yaml`, because other features (camera) still use it.
No manifest change: both permissions are already declared.

## Files to change

- `lib/models/location_result.dart`
- `lib/services/location_service.dart`
- `lib/screens/code_forge_screen.dart`
- `lib/l10n/app_en.arb`, `lib/l10n/app_ml.arb`, `lib/l10n/app_sa.arb` (+ generated files in
  `lib/l10n/gen/`)
- `test/services/location_service_test.dart`
- `test/screens/code_forge_screen_test.dart`
- `docs/security.md`

## Security impact

Touches location permission handling only. No new permission, no manifest change, no new
dependency, no network or storage change. The position is still read once, on tap, and is
not stored or sent anywhere. The user now gets a correct message instead of "denied" when
they allow approximate location.

## Checks after the change

- `flutter gen-l10n`, `dart format .`, `flutter analyze` (zero issues), `flutter test`.
- ARB key parity and Sanskrit Hindi-marker tests pass.
- On-device check (only with the user's go-ahead, on the dev flavor): choose "Approximate" in
  the dialog and see the fields fill and the warning appear.

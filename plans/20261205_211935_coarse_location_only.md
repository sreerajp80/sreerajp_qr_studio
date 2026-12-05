# Use coarse location only (Google Play Minimum Scope Location policy)

**Status:** completed

## The issue

Google Play's new **Minimum Scope Location** policy takes effect on **27 January 2027**. From
then, Play acts against apps that ask for `ACCESS_FINE_LOCATION` without a Play Console
declaration. Fine location is granted only when the feature cannot work with coarse location
or with the Android 17 location button.

QR Forge uses location for one thing: CodeForge "Use My Location", a one-time, user-started
fill of a map QR code. This is the "one-time" use case the policy points away from fine
location, so a declaration would likely be refused.

Decision (from the user): **remove fine location now and keep coarse only.** No Play Console
declaration is then needed. The location button may be looked at later, when the app moves to
target API 37.

## The fix

1. **Manifest**: remove `ACCESS_FINE_LOCATION`; keep `ACCESS_COARSE_LOCATION`. Update the
   comment. (Checked: none of the app's 170 hosted plugins adds a location permission through
   manifest merging.)
2. **`LocationService`**: read the position with `LocationAccuracy.low` instead of `high`.
   Low maps to the low-power (network / Wi-Fi / cell) provider, which suits coarse access and
   does not switch on GPS. The permission and accuracy check from the last change stays as it
   is: with coarse only, `getLocationAccuracy()` returns `reduced`, so every result is marked
   approximate and the warning shows each time. The `precise` branch is kept for a future
   location button.
3. **Settings → permissions list** (`settings_screen.dart`): remove `'ACCESS_FINE_LOCATION'`
   from the location entry.
4. **Strings** (en, ml, sa; update `@` descriptions in `app_en.arb` where the meaning changes):
   - `helpCodeForgeGeoApproximate`: drop "allow precise location in your phone settings"
     (the app no longer asks for it).
     - en: "This place is approximate and may be a few kilometres off. Check the numbers, or
       type the exact place."
     - ml: "ഈ സ്ഥലം ഏകദേശമാണ്, ഏതാനും കിലോമീറ്റർ മാറിയിരിക്കാം. നമ്പറുകൾ പരിശോധിക്കുക,
       അല്ലെങ്കിൽ കൃത്യമായ സ്ഥലം സ്വയം നൽകുക."
     - sa: "एतत् स्थानम् अनुमानितम्, कतिपयैः किलोमीटरैः भिन्नं स्यात्। अङ्कान् परीक्षस्व,
       अथवा यथार्थं स्थानं स्वयं लिख।"
   - `helpPermLocationDesc`: say the place is **approximate** ("to put your approximate
     current place into a map QR code"; ml "ഏകദേശ"; sa "अनुमानितं").
   - `helpGuideCodeForgeTypeBullet6`: say it fills in **roughly** where you are (ml "ഏകദേശം";
     sa "अनुमानितं").
   - Run `flutter gen-l10n`. Malayalam and Sanskrit flagged for native-reader review.
5. **Docs**: `docs/security.md` permissions table: location row lists only
   `ACCESS_COARSE_LOCATION`, says the place is approximate (a few kilometres), and notes that
   fine location was removed for the Minimum Scope Location policy.
6. **Tests**: no logic changes in tested code paths, so existing tests should pass as they are.
   Run all checks.

## Files to change

- `android/app/src/main/AndroidManifest.xml`
- `lib/services/location_service.dart`
- `lib/screens/settings_screen.dart`
- `lib/l10n/app_en.arb`, `lib/l10n/app_ml.arb`, `lib/l10n/app_sa.arb` (+ generated
  `lib/l10n/gen/`)
- `docs/security.md`

## Known limit

On a phone **without Google Play services and older than Android 12**, geolocator falls back
to Android's own `LocationManager` and may pick the GPS provider, which coarse-only access may
not allow. The lookup then fails safely ("Could not get location") and the user types the
place. Phones with Play services, or Android 12+, are not affected.

## Security impact

Reduces permissions: removes `ACCESS_FINE_LOCATION`. No new permission, dependency, network or
storage change. Position is still read once, on tap, never stored or sent anywhere.

## Play Console follow-up (for the user, after release)

- No Location Permissions declaration is needed once a release without fine location is live
  on every track. Older releases still active on any track (including testing tracks) may
  still count, so check that they are replaced.
- Data safety form: unchanged (location is not sent off the phone).

## Checks after the change

- `flutter gen-l10n`, `dart format .`, `flutter analyze` (zero issues), `flutter test`.
- Optional, with the user's go-ahead: a dev build, then check the merged manifest has no
  `ACCESS_FINE_LOCATION`, and stop Gradle daemons afterwards.

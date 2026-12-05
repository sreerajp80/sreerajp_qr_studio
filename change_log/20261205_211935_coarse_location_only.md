# Change log: use coarse location only

Implements plan: `plans/20261205_211935_coarse_location_only.md`

## Why

Google Play's Minimum Scope Location policy (in force 27 January 2027) needs a Play Console
declaration for any app that asks for `ACCESS_FINE_LOCATION`. CodeForge "Use My Location" is a
one-time, user-started action, which the policy expects to use coarse location or the
Android 17 location button. Fine location is removed, so no declaration is needed.

## What changed

- `android/app/src/main/AndroidManifest.xml`: removed `ACCESS_FINE_LOCATION`; kept
  `ACCESS_COARSE_LOCATION`; comment explains why.
- `lib/services/location_service.dart`: position is read with `LocationAccuracy.low`
  (low-power network provider, no GPS). Doc comment notes that results are approximate today
  and that the precise branch is kept for a future location button.
- `lib/screens/settings_screen.dart`: the permissions list shows only
  `ACCESS_COARSE_LOCATION` for location.
- `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` (+ generated `lib/l10n/gen/`):
  - `helpCodeForgeGeoApproximate`: no longer tells the user to allow precise location; now
    says the place is approximate and suggests checking or typing the exact place. `@`
    description updated.
  - `helpPermLocationDesc` and `helpGuideCodeForgeTypeBullet6`: now say the place is
    approximate / rough.
- `docs/security.md`: the location row lists coarse only and records the policy reason.

Plugins were checked: none of the 170 hosted plugins adds a location permission through
manifest merging.

## Checks

- `flutter gen-l10n`: done.
- `dart format`: no changes needed.
- `flutter analyze`: no issues.
- `flutter test`: all 1005 tests passed.
- Not yet done: a build to confirm the merged manifest has no `ACCESS_FINE_LOCATION`, and an
  on-device check that "Use My Location" fills the fields and shows the warning.

## Known limit

On phones without Google Play services and older than Android 12, the lookup may fail with
"Could not get location"; the user can type the place.

## Play Console follow-up

- No Location Permissions declaration is needed once every active track runs a build without
  fine location. Replace older builds still active on testing tracks.
- Data safety form: unchanged.

## For native-reader review

- Malayalam: `helpCodeForgeGeoApproximate` ("ഈ സ്ഥലം ഏകദേശമാണ്, …"), and the word "ഏകദേശ" /
  "ഏകദേശം" added to `helpPermLocationDesc` and `helpGuideCodeForgeTypeBullet6`.
- Sanskrit: `helpCodeForgeGeoApproximate` ("एतत् स्थानम् अनुमानितम्, …"), and "अनुमानितं" added
  to `helpPermLocationDesc` and `helpGuideCodeForgeTypeBullet6`.

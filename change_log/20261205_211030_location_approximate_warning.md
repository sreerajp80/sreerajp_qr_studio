# Change log: use approximate location with a warning in CodeForge

Implements plan: `plans/20261205_211030_location_approximate_warning.md`

## What changed

- `lib/models/location_result.dart`: new `LocationAccess` enum (`denied`, `approximate`,
  `precise`). `LocationResult.success` has a new `isApproximate` flag (default `false`).
- `lib/services/location_service.dart`: the permission request now uses `geolocator`
  (`checkPermission`, then `requestPermission` if needed, then `getLocationAccuracy`) instead
  of `permission_handler`'s `Permission.location`. With `permission_handler`, choosing
  "Approximate" on Android 12+ came back as "denied". Now an approximate grant reads the
  position and marks the result `isApproximate`. The test hook returns `LocationAccess`.
- `lib/screens/code_forge_screen.dart`: after an approximate result, the coordinate fields are
  filled as before, and a floating SnackBar (6 seconds) shows the warning.
- `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb`: new key `helpCodeForgeGeoApproximate`
  (with `@` description in English). Generated files in `lib/l10n/gen/` updated.
- `test/services/location_service_test.dart`: tests use the new hook type; new tests for the
  precise and approximate cases.
- `test/screens/code_forge_screen_test.dart`: new test for the approximate warning; the precise
  test now also checks that no warning is shown.
- `docs/security.md`: location row in the permissions table notes the approximate case.

`permission_handler` stays as a dependency (used by other features). No manifest change.

## Checks

- `flutter gen-l10n`: done.
- `dart format`: no changes needed.
- `flutter analyze`: no issues.
- `flutter test`: all 1005 tests passed (includes ARB key parity and the Sanskrit checks).
- Not yet checked on a device. Suggested check (dev flavor): tap "Use My Location", choose
  "Approximate" in the Android dialog, and confirm the fields fill and the warning shows.

## For native-reader review

- Malayalam `helpCodeForgeGeoApproximate`: "ഏകദേശ ലൊക്കേഷൻ മാത്രമേ അനുവദിച്ചിട്ടുള്ളൂ, …"
- Sanskrit `helpCodeForgeGeoApproximate`: "केवलम् अनुमानितं स्थानम् अनुज्ञातम्, …"
  ("किलोमीटर" is a borrowed unit word; "दूरभाषस्य विन्यासेषु" is used for "phone settings").

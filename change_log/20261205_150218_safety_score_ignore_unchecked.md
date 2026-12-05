# Change log: safety score counts only the checks that really ran

Implements plan: [plans/20261205_145905_safety_score_ignore_unchecked.md](../plans/20261205_145905_safety_score_ignore_unchecked.md)

## What changed

- `lib/models/safety_check_result.dart`: new `inconclusiveKeys` set and `isInconclusive` getter.
  A result is inconclusive when its check could not finish (network or service unavailable, API
  error, rate limit). This is now the one list. The VirusTotal, URLhaus, PhishTank and OpenPhish
  error keys, which the old list missed, are on it.
- `lib/services/url_safety_service.dart`: new `static int safetyScoreOf(checks)`. It is
  passed ÷ counted × 100, rounded. "Counted" leaves out `skipped` and `isInconclusive` results.
  If no check could run, the score is 100.
- `lib/providers/scan_provider.dart`:
  - `currentSafetyScore` uses `safetyScoreOf`.
  - `hasNetworkError` uses `isInconclusive`.
  - The old `_networkErrorKeys` set is removed.
- `lib/providers/batch_scan_provider.dart`: the batch score uses `safetyScoreOf`. The safe / unsafe
  flag and the "score 0 when the run throws" case are unchanged.

## Tests

- New `test/models/safety_check_result_test.dart`. It covers which keys are inconclusive, including
  that an expired, not-yet-valid or untrusted certificate is a real failure.
- `test/services/url_safety_service_test.dart`: these four score cases give the results from the
  plan's examples table:
  - a safe link scanned offline → 100;
  - one failure with several skipped checks → 67;
  - two failures out of three → 33;
  - nothing could run → 100.
- `test/providers/scan_provider_race_test.dart`:
  - an unavailable check doesn't lower the score;
  - the "check again" flag is set for a VirusTotal error.
- `test/providers/batch_scan_provider_test.dart`: an unavailable check doesn't lower the batch
  score.

## Checks

- `dart format .`: no changes needed.
- `flutter analyze`: no issues.
- `flutter test`: 1003 tests, all passed.
- Phone check not done yet. It needs a new dev build installed on the phone, which needs the
  user's OK first.

## Not changed (as planned)

- The result screen's safe / unsafe verdict still counts a "could not check" result against the
  link, and offers "check again".
- Old History rows keep their saved score.

## Follow-up idea (not part of this plan)

A failed lookalike (homograph) check gives a score of about 67 (amber) when two other checks pass.
A rule that sends some failures, such as a lookalike host, straight to red would change what the
score means. It needs its own plan if wanted.

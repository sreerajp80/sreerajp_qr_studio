# Safety score: count only the checks that really ran

**Status:** completed

## Background

The History change ([plans/20261205_142618_history_list_redesign.md](20261205_142618_history_list_redesign.md))
now saves the real safety score of each scanned link, and History shows a risk badge when the score
is below 100. While checking how that behaves offline, a side effect turned up.

## The issues

1. **"Could not check" counts as "failed".** When a check cannot finish (no internet, server down,
   API error), it returns `passed: false`. For example, `redirectUnavailable`,
   `homographUnavailable` and `urlhausUnavailable` all do this. The score is
   `passed ÷ all checks`, so a safe link scanned offline gets a lower score. Since the History
   change, that row also shows an amber or red badge it does not deserve. Too many false warnings
   teach people to ignore the real ones.
2. **"Skipped" and "rate limited" count as "passed".** A check with no API key, or one turned off
   (`skipped: true`), or one that hit its daily limit (`…RateLimited`, `passed: true`), adds a free
   pass. A real failure is then diluted. For example, 1 failure out of 10 gives 90, which is only
   amber, even when 9 of those 10 checks never ran.
3. **The "check again" key list is incomplete.** `ScanProvider._networkErrorKeys` decides when the
   result screen offers the "check again" button. It misses the VirusTotal, URLhaus, PhishTank and
   OpenPhish error keys. So when only those fail, the button does not appear.
4. **The score maths is written twice.** `ScanProvider.currentSafetyScore` and
   `BatchScanProvider._runBackgroundUrlSafety` each have their own copy.

Checked and safe: a rejected certificate always gives `sslExpired`, `sslNotYetValid` or
`sslUntrusted`, which are real failures. `sslUnverifiable` only appears when no certificate was seen
at all (the connection failed). So treating `sslUnverifiable` as "could not check" never hides a bad
certificate.

## Files to change

| File | Change |
| ---- | ------ |
| `lib/models/safety_check_result.dart` | New getter `isInconclusive`, plus the one list of "could not check" message keys |
| `lib/services/url_safety_service.dart` | New `static int safetyScoreOf(List<SafetyCheckResult>)` |
| `lib/providers/scan_provider.dart` | `currentSafetyScore` uses `safetyScoreOf`; `hasNetworkError` uses `isInconclusive`; remove `_networkErrorKeys` |
| `lib/providers/batch_scan_provider.dart` | Batch score uses `safetyScoreOf` |
| `test/models/safety_check_result_test.dart` (new) | Which results are inconclusive |
| `test/services/url_safety_service_test.dart` | Score rules |
| `test/providers/scan_provider_race_test.dart` | Offline-style results give no false score |
| `test/providers/batch_scan_provider_test.dart` | Batch uses the same rule |

## The fix

### A. One list of "could not check" results

`SafetyCheckResult.isInconclusive` is true when `message.key` is one of these:

- **Already in today's list:** `sslUnverifiable`, `sslCheckFailed`, `redirectUnavailable`,
  `patternUnavailable`, `shortenerUnavailable`, `shortenerOfflineHeuristics`,
  `homographUnavailable`, `maliciousUnavailable`, `maliciousApiError`, `maliciousRateLimited`.
- **Added:** `virusTotalUnavailable`, `virusTotalApiError`, `virusTotalRateLimited`,
  `urlhausUnavailable`, `urlhausApiError`, `phishTankUnavailable`, `phishTankApiError`,
  `openPhishUnavailable`.

It is a plain getter on an immutable model, with no I/O. The list moves out of `ScanProvider`, so
there is only one copy.

### B. One score rule

`UrlSafetyService.safetyScoreOf(checks)`:

- It counts only the checks that really ran: not `skipped` and not `isInconclusive`.
- The score is the rounded value of `passed ÷ counted × 100`.
- If no check could run, the score is **100**. "We don't know" is not "risky", so there is no
  badge. The result screen still shows that the checks could not finish.

Both `ScanProvider.currentSafetyScore` and the batch scan use it. The batch's error case
(`score 0` when the whole check run throws) stays as it is.

### C. "Check again" button

`ScanProvider.hasNetworkError` becomes `_safetyChecks.any((c) => c.isInconclusive)`. With the longer
list from A, the button now also shows when only VirusTotal, URLhaus, PhishTank or OpenPhish could
not finish.

## What does not change

- **The safe / unsafe verdict (`isSafeUrl`) and the result screen's verdict card.** A "could not
  check" result still counts against the verdict there, and the screen offers "check again". Being
  careful on the result screen is right: the user is about to open the link. This plan only changes
  the number saved to History and to batch results.
- **Old History rows.** They keep the score they were saved with. Only new scans use the new rule.
- No database, ARB or UI changes.

## Examples (expected after the change)

| Situation | Today | After |
| --------- | ----- | ----- |
| Safe link, offline, 3 local checks pass, 2 network checks "unavailable", 5 skipped | 80 (amber badge) | 100 (no badge) |
| Lookalike link: homograph fails, 2 other local checks pass, 7 skipped | 90 (amber) | 67 (amber) |
| Lookalike link with 2 failures out of 3 checks that ran | 80 (amber) | 33 (red) |
| Nothing could run | depends | 100 (no badge) |

## Security impact

Touches how link-safety results are scored (no network, storage, permission or dependency change).
The score is now more honest in both directions: offline scans of safe links no longer look risky,
and real failures are no longer watered down by checks that never ran. The safe / unsafe verdict the
user sees before opening a link is unchanged.

## Checks after the change

- `dart format .`, `flutter analyze` (zero issues), `flutter test` (all pass).
- Phone check (offline and online scan of a safe link and a lookalike link) needs a new dev build,
  which I'll ask about first.

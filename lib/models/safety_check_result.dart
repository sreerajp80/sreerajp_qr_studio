import 'package:sreerajp_qr_studio/models/app_message.dart';

/// Outcome of one link safety check.
///
/// [checkName] and [message] carry message keys, not English text, so the
/// service layer stays free of UI strings. The screen turns them into words
/// with `appMessageText`.
class SafetyCheckResult {
  final AppMessage checkName;
  final bool passed;
  final AppMessage message;

  /// True when the check did not run (no API key, service turned off, or
  /// skipped in private mode). A skipped check also has [passed] set, so it
  /// never counts as a failure.
  final bool skipped;

  const SafetyCheckResult({
    required this.checkName,
    required this.passed,
    required this.message,
    this.skipped = false,
  });

  /// Message keys that mean the check started but could not finish: the
  /// network or the remote service was unavailable, returned an error, or
  /// hit its rate limit. Such a result says nothing about the link itself.
  static const Set<AppMessageKey> inconclusiveKeys = {
    AppMessageKey.sslUnverifiable,
    AppMessageKey.sslCheckFailed,
    AppMessageKey.redirectUnavailable,
    AppMessageKey.patternUnavailable,
    AppMessageKey.shortenerUnavailable,
    AppMessageKey.shortenerOfflineHeuristics,
    AppMessageKey.homographUnavailable,
    AppMessageKey.maliciousUnavailable,
    AppMessageKey.maliciousApiError,
    AppMessageKey.maliciousRateLimited,
    AppMessageKey.virusTotalUnavailable,
    AppMessageKey.virusTotalApiError,
    AppMessageKey.virusTotalRateLimited,
    AppMessageKey.urlhausUnavailable,
    AppMessageKey.urlhausApiError,
    AppMessageKey.phishTankUnavailable,
    AppMessageKey.phishTankApiError,
    AppMessageKey.openPhishUnavailable,
  };

  /// True when the check could not finish (see [inconclusiveKeys]), so its
  /// result is neither a pass nor a failure for the link.
  bool get isInconclusive => inconclusiveKeys.contains(message.key);
}

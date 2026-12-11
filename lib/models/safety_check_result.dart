import 'package:sreerajp_qr_studio/models/app_message.dart';

/// How serious a failed safety check is. [penalty] is the number of points
/// it takes off the 100-point safety score
/// (`UrlSafetyService.safetyScoreOf`).
enum SafetySeverity {
  /// Not a finding about the link (for example a wrong API key).
  none(0),

  /// A weak hint, often harmless (a "possible" short link).
  low(10),

  /// Worth care (no HTTPS, a known link shortener).
  medium(25),

  /// A strong warning sign (lookalike letters, `user@` before the host).
  high(50),

  /// The link is on a known blocklist.
  critical(100);

  const SafetySeverity(this.penalty);

  final int penalty;

  /// The next step up, used when many patterns are found together.
  SafetySeverity get raised =>
      SafetySeverity.values[(index + 1).clamp(0, values.length - 1)];
}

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

  /// True when this is a real finding about the link: the check ran, did not
  /// pass, and did finish.
  bool get isFinding => !passed && !skipped && !isInconclusive;

  /// Severity of each failure message. Keys not listed here count as
  /// [SafetySeverity.medium]. [AppMessageKey.patternDetected] is worked out
  /// from the patterns it lists ([patternSeverities]).
  static const Map<AppMessageKey, SafetySeverity> _severityByKey = {
    // Blocklists.
    AppMessageKey.maliciousThreats: SafetySeverity.critical,
    AppMessageKey.virusTotalThreats: SafetySeverity.critical,
    AppMessageKey.urlhausMalware: SafetySeverity.critical,
    AppMessageKey.phishTankPhishing: SafetySeverity.critical,
    AppMessageKey.openPhishPhishing: SafetySeverity.critical,
    // Lookalike letters.
    AppMessageKey.homographLookalikes: SafetySeverity.high,
    AppMessageKey.homographMixedScripts: SafetySeverity.high,
    AppMessageKey.homographPunycode: SafetySeverity.high,
    AppMessageKey.homographPunycodeInvalid: SafetySeverity.high,
    // Certificates.
    AppMessageKey.sslExpired: SafetySeverity.high,
    AppMessageKey.sslNotYetValid: SafetySeverity.high,
    AppMessageKey.sslUntrusted: SafetySeverity.high,
    AppMessageKey.httpsNotUsed: SafetySeverity.medium,
    // Short links and redirects.
    AppMessageKey.shortenerKnown: SafetySeverity.medium,
    AppMessageKey.shortenerRedirect: SafetySeverity.medium,
    AppMessageKey.shortenerPossibleShortDomain: SafetySeverity.low,
    AppMessageKey.shortenerPossibleTld: SafetySeverity.low,
    AppMessageKey.shortenerPossibleRandomPath: SafetySeverity.low,
    AppMessageKey.redirectSuspiciousChain: SafetySeverity.medium,
    AppMessageKey.redirectLoop: SafetySeverity.medium,
    // Settings problems, not findings about the link.
    AppMessageKey.maliciousInvalidKey: SafetySeverity.none,
    AppMessageKey.virusTotalInvalidKey: SafetySeverity.none,
    AppMessageKey.urlhausInvalidKey: SafetySeverity.none,
  };

  /// Severity of each pattern that [AppMessageKey.patternDetected] can list.
  static const Map<AppMessageKey, SafetySeverity> patternSeverities = {
    AppMessageKey.patternIpAddress: SafetySeverity.high,
    AppMessageKey.patternUserInfo: SafetySeverity.high,
    AppMessageKey.patternBrandLookalike: SafetySeverity.high,
    AppMessageKey.patternDataUri: SafetySeverity.high,
    AppMessageKey.patternUnusualPort: SafetySeverity.medium,
    AppMessageKey.patternPhishingKeywords: SafetySeverity.medium,
    AppMessageKey.patternManySubdomains: SafetySeverity.low,
    AppMessageKey.patternManyDashes: SafetySeverity.low,
    AppMessageKey.patternLongNumbers: SafetySeverity.low,
  };

  /// How serious this result is. [SafetySeverity.none] unless it is a real
  /// finding ([isFinding]).
  SafetySeverity get severity {
    if (!isFinding) return SafetySeverity.none;
    if (message.key == AppMessageKey.patternDetected) {
      return _patternSeverity(message.args['patterns'] ?? '');
    }
    return _severityByKey[message.key] ?? SafetySeverity.medium;
  }

  /// The highest severity among the listed patterns, one step higher when
  /// three or more are found together.
  static SafetySeverity _patternSeverity(String patterns) {
    final names = patterns.split(',').where((n) => n.isNotEmpty).toList();
    var worst = SafetySeverity.low;
    for (final name in names) {
      final key = AppMessageKey.values.where((k) => k.name == name);
      final level = key.isEmpty
          ? SafetySeverity.medium
          : patternSeverities[key.first] ?? SafetySeverity.medium;
      if (level.index > worst.index) worst = level;
    }
    return names.length >= 3 ? worst.raised : worst;
  }
}

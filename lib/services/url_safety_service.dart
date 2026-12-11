import 'dart:convert';

import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sreerajp_qr_studio/core/logging/app_logger.dart';
import 'package:sreerajp_qr_studio/models/app_message.dart';
import 'package:sreerajp_qr_studio/models/safety_check_result.dart';
import 'package:sreerajp_qr_studio/models/safety_level.dart';
import 'package:sreerajp_qr_studio/services/punycode.dart';

class UrlSafetyService {
  /// SharedPreferences key for the opt-in "active online checks" setting.
  /// When false (the default) the service never connects to the scanned
  /// server, so the device IP and User-Agent are not exposed to it.
  static const String activeProbingPrefKey = 'active_probing_enabled';

  /// Secure-storage keys for the API-key based providers.
  static const String safeBrowsingApiKeyStorageKey =
      'google_safe_browsing_api_key';
  static const String virusTotalApiKeyStorageKey = 'virustotal_api_key';
  static const String urlhausApiKeyStorageKey = 'urlhaus_api_key';

  /// All API-key storage keys, used to count configured providers.
  static const List<String> apiKeyStorageKeys = [
    safeBrowsingApiKeyStorageKey,
    virusTotalApiKeyStorageKey,
    urlhausApiKeyStorageKey,
  ];

  final http.Client _httpClient;
  final FlutterSecureStorage _secureStorage;

  UrlSafetyService({
    http.Client? httpClient,
    FlutterSecureStorage? secureStorage,
  }) : _httpClient = httpClient ?? _privacyClient(),
       _secureStorage = secureStorage ?? const FlutterSecureStorage();

  /// Production HTTP client used when none is injected. The inner [HttpClient]
  /// has `userAgent = null`, so outbound requests carry **no** User-Agent
  /// header at all — denying the scanned server the `Dart/<version> (dart:io)`
  /// fingerprint that reveals Device/Browser/OS. (The public IP is inherent to
  /// a direct connection and cannot be hidden here.)
  static http.Client _privacyClient() =>
      IOClient(HttpClient()..userAgent = null);

  /// Sends one `HEAD` request that does **not** follow redirects, so a 3xx
  /// reply and its `location` header reach the caller. `package:http` follows
  /// redirects by default, which would hide them on a real device.
  Future<http.StreamedResponse> _headNoRedirect(Uri uri) async {
    final request = http.Request('HEAD', uri)..followRedirects = false;
    final response = await _httpClient
        .send(request)
        .timeout(const Duration(seconds: 5));
    await response.stream.drain<void>().timeout(const Duration(seconds: 5));
    return response;
  }

  /// Runs every check at the same time and returns the results in a fixed
  /// order. Each check catches its own errors, so one slow or failing
  /// service does not hold up or break the others.
  Future<List<SafetyCheckResult>> runAllChecks(String url) async {
    final activeProbing = await isActiveProbingEnabled();
    return Future.wait([
      checkSslCertificate(url, activeProbing: activeProbing),
      checkUrlRedirects(url, activeProbing: activeProbing),
      checkSuspiciousPatterns(url),
      checkUrlShorteners(url, activeProbing: activeProbing),
      checkHomographAttacks(url),
      checkGoogleSafeBrowsing(url),
      checkVirusTotal(url),
      checkUrlhaus(url),
      checkPhishTank(url),
      checkOpenPhish(url),
    ]);
  }

  /// Safety score from 0 (dangerous) to 100 (safe): 100 minus the penalty
  /// points of every real finding ([SafetyCheckResult.severity]), never
  /// below 0. Skipped checks and checks that could not finish
  /// ([SafetyCheckResult.isInconclusive]) take nothing off, so "we don't
  /// know" never looks risky. A blocklist hit alone gives 0.
  static int safetyScoreOf(List<SafetyCheckResult> checks) {
    var penalty = 0;
    for (final check in checks) {
      penalty += check.severity.penalty;
    }
    return (100 - penalty).clamp(0, 100);
  }

  /// [SafetyLevel] of [checks], from [safetyScoreOf].
  static SafetyLevel safetyLevelOf(List<SafetyCheckResult> checks) =>
      SafetyLevel.fromScore(safetyScoreOf(checks));

  /// True when [host] is [domain] itself or one of its sub-domains.
  /// `microsoft.com` is not `t.co`; `sub.bit.ly` is `bit.ly`.
  static bool isSameOrSubdomain(String host, String domain) =>
      host == domain || host.endsWith('.$domain');

  /// The authority part of [url] as written (`user@host:port`), without
  /// percent-encoding. Empty when the text has no `://`.
  static String rawAuthorityOf(String url) {
    final schemeEnd = url.indexOf('://');
    if (schemeEnd < 0) return '';
    final rest = url.substring(schemeEnd + 3);
    // Browsers treat a backslash like '/', so it ends the authority too.
    final end = rest.indexOf(RegExp(r'[/?#\\]'));
    return end < 0 ? rest : rest.substring(0, end);
  }

  /// The host of [url] as written, so non-ASCII letters are kept. Drops the
  /// user-info part (everything up to the last `@`) and the port. A link like
  /// `https://paypal.com@evil.example` returns `evil.example`, the real host.
  static String rawHostOf(String url) {
    final authority = rawAuthorityOf(url);
    if (authority.isEmpty && !url.contains('://')) {
      return Uri.tryParse(url)?.host ?? '';
    }
    final hostPort = authority.substring(authority.lastIndexOf('@') + 1);
    if (hostPort.startsWith('[')) {
      final close = hostPort.indexOf(']');
      return close < 0 ? hostPort : hostPort.substring(0, close + 1);
    }
    final colon = hostPort.indexOf(':');
    return colon < 0 ? hostPort : hostPort.substring(0, colon);
  }

  /// Brands that phishing links often copy. Names of 6 or more letters are
  /// also matched with one letter added, missing or changed (`paypai`);
  /// shorter ones only through look-alike swaps, to avoid real words.
  static const List<String> _phishedBrands = [
    'paypal',
    'google',
    'apple',
    'microsoft',
    'amazon',
    'facebook',
    'instagram',
    'whatsapp',
    'netflix',
    'sbi',
    'hdfc',
    'icici',
    'paytm',
    'phonepe',
  ];

  /// Look-alike swaps: digits and letter pairs that read like a letter.
  static const Map<String, String> _lookalikeSwaps = {
    'rn': 'm',
    'vv': 'w',
    '0': 'o',
    '3': 'e',
    '4': 'a',
    '5': 's',
    '7': 't',
    '8': 'b',
  };

  /// The brand that [host] imitates, or null. A host whose own site name is
  /// the brand (`paypal.com`, `amazon.co.in`, `mail.google.com`) is the real
  /// brand and returns null; so does a word that only contains a brand
  /// without a swapped letter.
  static String? brandLookalikeOf(String host) {
    final labels = host
        .toLowerCase()
        .split('.')
        .where((l) => l.isNotEmpty)
        .toList();
    if (labels.length < 2 || RegExp(r'^[\d.]+$').hasMatch(host)) return null;

    // The site name: `example` in `a.example.com` and `example.co.in`.
    final secondLast = labels[labels.length - 2];
    final siteName =
        labels.length >= 3 &&
            labels.last.length == 2 &&
            const {'co', 'com', 'org', 'net', 'gov', 'ac'}.contains(secondLast)
        ? labels[labels.length - 3]
        : secondLast;

    final tokens = labels
        .take(labels.length - 1)
        .expand((l) => l.split(RegExp(r'[-_]')))
        .where((t) => t.isNotEmpty);

    for (final brand in _phishedBrands) {
      if (siteName == brand) continue;
      for (final token in tokens) {
        if (token.contains(brand)) continue;
        // `1` reads as `l` (paypa1) or `i` (1c1c1), so try both.
        for (final one in const ['l', 'i']) {
          var swapped = token.replaceAll('1', one);
          _lookalikeSwaps.forEach((from, to) {
            swapped = swapped.replaceAll(from, to);
          });
          final match = brand.length >= 5
              ? swapped.contains(brand)
              : swapped == brand;
          if (match) return brand;
        }
        if (brand.length >= 6 && _isOneEditAway(token, brand)) return brand;
      }
    }
    return null;
  }

  /// True when [a] and [b] differ by exactly one added, missing or changed
  /// letter.
  static bool _isOneEditAway(String a, String b) {
    if (a == b || (a.length - b.length).abs() > 1) return false;
    var i = 0;
    var j = 0;
    var edits = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        i++;
        j++;
        continue;
      }
      if (++edits > 1) return false;
      if (a.length > b.length) {
        i++;
      } else if (a.length < b.length) {
        j++;
      } else {
        i++;
        j++;
      }
    }
    return edits + (a.length - i) + (b.length - j) == 1;
  }

  /// Whether the user has opted into active online checks (default false).
  /// Exposed so the UI can tell the user when links were checked privately.
  Future<bool> isActiveProbingEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(activeProbingPrefKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Whether a non-empty API key is saved under [storageKey].
  /// The key value itself never leaves this service.
  Future<bool> hasApiKey(String storageKey) async {
    try {
      final value = await _secureStorage.read(key: storageKey);
      return value != null && value.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Saves [value] as the API key under [storageKey] in secure storage.
  Future<void> saveApiKey(String storageKey, String value) =>
      _secureStorage.write(key: storageKey, value: value);

  /// Removes the API key saved under [storageKey].
  Future<void> deleteApiKey(String storageKey) =>
      _secureStorage.delete(key: storageKey);

  /// Number of turned-on providers: saved API keys plus the enabled
  /// PhishTank and OpenPhish feeds.
  Future<int> countActiveProviders() async {
    var count = 0;
    for (final key in apiKeyStorageKeys) {
      if (await hasApiKey(key)) count++;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(phishTankEnabledPrefKey) ?? false) count++;
      if (prefs.getBool(openPhishEnabledPrefKey) ?? false) count++;
    } catch (_) {
      // Preferences unavailable: count only the API keys.
    }
    return count;
  }

  /// Why the platform rejected a certificate: out of its dates, or else not
  /// trusted (self-signed, issued for another site, or unknown issuer).
  static AppMessage certificateProblem({
    required DateTime startValidity,
    required DateTime endValidity,
    required DateTime now,
  }) {
    if (endValidity.isBefore(now)) {
      return const AppMessage(AppMessageKey.sslExpired);
    }
    if (startValidity.isAfter(now)) {
      return const AppMessage(AppMessageKey.sslNotYetValid);
    }
    return const AppMessage(AppMessageKey.sslUntrusted);
  }

  Future<SafetyCheckResult> checkSslCertificate(
    String url, {
    bool activeProbing = false,
  }) async {
    try {
      final uri = Uri.parse(url);

      if (uri.scheme != 'https') {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameHttps),
          passed: false,
          message: AppMessage(AppMessageKey.httpsNotUsed),
        );
      }

      // Privacy: without active probing we do not open a socket to the scanned
      // server (which would expose the device IP and User-Agent). We only
      // confirm the URL uses an encrypted (https) scheme.
      if (!activeProbing) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameSsl),
          passed: true,
          message: AppMessage(AppMessageKey.sslPrivateModeOk),
        );
      }

      final client = HttpClient();
      // Don't leak the default `Dart/<version> (dart:io)` fingerprint.
      client.userAgent = null;
      // Set only when the platform rejects the certificate.
      AppMessage? certProblem;

      // Certificate checks are never turned off (engineering standard
      // §15.1): a rejected certificate always stays rejected. The callback
      // only records why, so the result can say it.
      client.badCertificateCallback = (cert, host, port) {
        certProblem = certificateProblem(
          startValidity: cert.startValidity,
          endValidity: cert.endValidity,
          now: DateTime.now(),
        );
        return false;
      };

      try {
        final request = await client
            .getUrl(uri)
            .timeout(const Duration(seconds: 5));
        request.followRedirects = false;
        final response = await request.close();
        await response.drain<void>();
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameSsl),
          passed: true,
          message: AppMessage(AppMessageKey.sslValid),
        );
      } catch (e) {
        return SafetyCheckResult(
          checkName: const AppMessage(AppMessageKey.checkNameSsl),
          passed: false,
          message:
              certProblem ?? const AppMessage(AppMessageKey.sslUnverifiable),
        );
      } finally {
        client.close();
      }
    } catch (e) {
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNameSsl),
        passed: false,
        message: AppMessage(AppMessageKey.sslCheckFailed),
      );
    }
  }

  Future<SafetyCheckResult> checkUrlRedirects(
    String url, {
    bool activeProbing = false,
  }) async {
    // Privacy: following redirects requires contacting the destination (and
    // each hop), exposing the device IP/User-Agent. Skip it unless the user
    // explicitly opted into active online checks.
    if (!activeProbing) {
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNameRedirect),
        passed: true,
        message: AppMessage(AppMessageKey.redirectSkippedPrivate),
        skipped: true,
      );
    }
    try {
      var redirectCount = 0;
      var currentUrl = url;
      final visitedUrls = <String>{};

      while (redirectCount < 5) {
        if (visitedUrls.contains(currentUrl)) {
          return const SafetyCheckResult(
            checkName: AppMessage(AppMessageKey.checkNameRedirect),
            passed: false,
            message: AppMessage(AppMessageKey.redirectLoop),
          );
        }

        visitedUrls.add(currentUrl);

        final response = await _headNoRedirect(Uri.parse(currentUrl));

        final sc = response.statusCode;
        if (sc < 300 || sc >= 400) break;

        redirectCount++;
        final location = response.headers['location'];
        if (location == null) break;

        currentUrl = Uri.parse(currentUrl).resolve(location).toString();
      }

      if (redirectCount == 0) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameRedirect),
          passed: true,
          message: AppMessage(AppMessageKey.redirectNone),
        );
      } else if (redirectCount >= 3) {
        return SafetyCheckResult(
          checkName: const AppMessage(AppMessageKey.checkNameRedirect),
          passed: false,
          message: AppMessage(
            AppMessageKey.redirectSuspiciousChain,
            args: {'count': '$redirectCount'},
          ),
        );
      } else {
        return SafetyCheckResult(
          checkName: const AppMessage(AppMessageKey.checkNameRedirect),
          passed: true,
          message: AppMessage(
            AppMessageKey.redirectWithinRange,
            args: {'count': '$redirectCount'},
          ),
        );
      }
    } catch (e) {
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNameRedirect),
        passed: false,
        message: AppMessage(AppMessageKey.redirectUnavailable),
      );
    }
  }

  Future<SafetyCheckResult> checkSuspiciousPatterns(String url) async {
    try {
      final uri = Uri.parse(url);
      final domain = uri.host.toLowerCase();

      final suspiciousPatterns = {
        AppMessageKey.patternIpAddress: RegExp(
          r'\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}',
        ),
        AppMessageKey.patternManyDashes: RegExp(r'[-_]{4,}'),
        AppMessageKey.patternPhishingKeywords: RegExp(
          r'(login|signin|verify|secure|update|confirm|account|suspend|locked).*[0-9]+',
        ),
        AppMessageKey.patternDataUri: RegExp(r'data:'),
        AppMessageKey.patternManySubdomains: RegExp(r'([\w-]+\.){4,}'),
      };

      final detectedPatterns = <String>[];
      for (final entry in suspiciousPatterns.entries) {
        if (entry.value.hasMatch(domain) || entry.value.hasMatch(uri.path)) {
          detectedPatterns.add(entry.key.name);
        }
      }

      // Long numbers are only odd in the host name. In the path they are
      // normal: phone numbers (wa.me/<number>), order numbers, video ids.
      if (RegExp(r'[0-9]{8,}').hasMatch(domain)) {
        detectedPatterns.add(AppMessageKey.patternLongNumbers.name);
      }

      // `https://bank.com@evil.example` opens evil.example: the text before
      // `@` is only a user name, but it looks like the site.
      if (uri.userInfo.isNotEmpty || rawAuthorityOf(url).contains('@')) {
        detectedPatterns.add(AppMessageKey.patternUserInfo.name);
      }

      // Web links almost never name a port; one other than 80/443 is a trap.
      final isWeb = uri.scheme == 'http' || uri.scheme == 'https';
      if (isWeb && uri.hasPort && uri.port != 80 && uri.port != 443) {
        detectedPatterns.add(AppMessageKey.patternUnusualPort.name);
      }

      // `paypa1-secure-login.com`: a brand name with swapped letters.
      if (brandLookalikeOf(domain) != null) {
        detectedPatterns.add(AppMessageKey.patternBrandLookalike.name);
      }

      if (detectedPatterns.isEmpty) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNamePattern),
          passed: true,
          message: AppMessage(AppMessageKey.patternNone),
        );
      }
      return SafetyCheckResult(
        checkName: const AppMessage(AppMessageKey.checkNamePattern),
        passed: false,
        message: AppMessage(
          AppMessageKey.patternDetected,
          args: {'patterns': detectedPatterns.join(',')},
        ),
      );
    } catch (e) {
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNamePattern),
        passed: false,
        message: AppMessage(AppMessageKey.patternUnavailable),
      );
    }
  }

  Future<SafetyCheckResult> checkUrlShorteners(
    String url, {
    bool activeProbing = false,
  }) async {
    try {
      final uri = Uri.parse(url);
      final domain = uri.host.toLowerCase();
      final path = uri.path;

      const knownShorteners = [
        'bit.ly',
        'tinyurl.com',
        'goo.gl',
        't.co',
        'ow.ly',
        'is.gd',
        'buff.ly',
        'adf.ly',
        'short.link',
        'cutt.ly',
        'rb.gy',
        'tiny.cc',
        'cli.gs',
        'lnkd.in',
        'bitly.com',
        'j.mp',
        'tinyarrows.com',
        'shortened.link',
        's.id',
      ];

      for (final shortener in knownShorteners) {
        if (isSameOrSubdomain(domain, shortener)) {
          return SafetyCheckResult(
            checkName: const AppMessage(AppMessageKey.checkNameShortener),
            passed: false,
            message: AppMessage(
              AppMessageKey.shortenerKnown,
              args: {'shortener': shortener},
            ),
          );
        }
      }

      var isSuspiciousShortener = false;
      AppMessage? reason;

      if (domain.length <= 8 && path.length <= 10 && path.length > 1) {
        isSuspiciousShortener = true;
        reason = const AppMessage(AppMessageKey.shortenerPossibleShortDomain);
      }

      const shortenerTLDs = ['.ly', '.gl', '.me', '.co', '.link', '.to', '.id'];
      for (final tld in shortenerTLDs) {
        if (domain.endsWith(tld) && domain.length <= 10) {
          isSuspiciousShortener = true;
          reason = AppMessage(
            AppMessageKey.shortenerPossibleTld,
            args: {'tld': tld},
          );
          break;
        }
      }

      if (path.length > 1 && path.length <= 10) {
        final pathWithoutSlash = path.substring(1);
        final hasOnlyAlphanumeric = RegExp(r'^[a-zA-Z0-9]+$')
            .hasMatch(pathWithoutSlash);
        final hasUpperAndLower =
            RegExp(r'[a-z]').hasMatch(pathWithoutSlash) &&
            RegExp(r'[A-Z]').hasMatch(pathWithoutSlash);
        if (hasOnlyAlphanumeric && hasUpperAndLower && domain.length <= 12) {
          isSuspiciousShortener = true;
          reason = const AppMessage(AppMessageKey.shortenerPossibleRandomPath);
        }
      }

      // Privacy: the network probe below contacts the scanned server (leaking
      // IP/User-Agent). Only run it when the user opted into active checks;
      // otherwise rely on the local known-list and heuristics above.
      var networkCheckCompleted = false;
      if (activeProbing) {
        try {
          final response = await _headNoRedirect(uri);
          networkCheckCompleted = true;

          final isRedirect =
              response.statusCode >= 300 && response.statusCode < 400;
          if (isRedirect && domain.length <= 12) {
            final location = response.headers['location'];
            if (location != null) {
              final redirectUri = uri.resolve(location);
              if (redirectUri.host != uri.host) {
                return SafetyCheckResult(
                  checkName: const AppMessage(AppMessageKey.checkNameShortener),
                  passed: false,
                  message: AppMessage(
                    AppMessageKey.shortenerRedirect,
                    args: {'host': redirectUri.host},
                  ),
                );
              }
            }
          }
        } catch (e, st) {
          AppLogger.error(
            'Could not check redirect for shortener detection',
            error: e,
            stackTrace: st,
          );
        }
      }

      if (isSuspiciousShortener) {
        return SafetyCheckResult(
          checkName: const AppMessage(AppMessageKey.checkNameShortener),
          passed: false,
          message: reason!,
        );
      } else if (activeProbing && !networkCheckCompleted) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameShortener),
          passed: false,
          message: AppMessage(AppMessageKey.shortenerOfflineHeuristics),
        );
      } else {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameShortener),
          passed: true,
          message: AppMessage(AppMessageKey.shortenerNone),
        );
      }
    } catch (e) {
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNameShortener),
        passed: false,
        message: AppMessage(AppMessageKey.shortenerUnavailable),
      );
    }
  }

  Future<SafetyCheckResult> checkHomographAttacks(String url) async {
    try {
      // Extract host from the raw URL string so Unicode characters are preserved.
      // Uri.parse percent-encodes non-ASCII host chars, which defeats lookalike detection.
      final rawHost = rawHostOf(url);

      // Punycode (`xn--`) is how lookalike letters travel as plain ASCII;
      // check the decoded text, not the encoding.
      final isEncoded = Punycode.hasEncodedLabel(rawHost);
      final decodedHost = isEncoded ? Punycode.decodeHost(rawHost) : rawHost;
      if (decodedHost == null) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameHomograph),
          passed: false,
          message: AppMessage(AppMessageKey.homographPunycodeInvalid),
        );
      }
      final domain = decodedHost.toLowerCase();

      const suspiciousChars = {
        'ı': 'i',
        'ł': 'l',
        'о': 'o',
        'а': 'a',
        'е': 'e',
        'с': 'c',
        'р': 'p',
        'х': 'x',
        'у': 'y',
        'ѕ': 's',
        'һ': 'h',
        'і': 'i',
        'ј': 'j',
        'ԁ': 'd',
        'ԛ': 'q',
        'ӏ': 'l',
        'ο': 'o',
        'υ': 'u',
        'ν': 'v',
        'ρ': 'p',
      };

      final foundChars = <String>[];
      for (final entry in suspiciousChars.entries) {
        if (domain.contains(entry.key)) {
          foundChars.add('${entry.key} → ${entry.value}');
        }
      }

      final hasLatin = RegExp(r'[a-zA-Z]').hasMatch(domain);
      final hasCyrillic = RegExp(r'[\u0400-\u04FF]').hasMatch(domain);
      final hasGreek = RegExp(r'[\u0370-\u03FF]').hasMatch(domain);

      var scriptCount = 0;
      if (hasLatin) scriptCount++;
      if (hasCyrillic) scriptCount++;
      if (hasGreek) scriptCount++;

      if (foundChars.isNotEmpty || scriptCount > 1) {
        return SafetyCheckResult(
          checkName: const AppMessage(AppMessageKey.checkNameHomograph),
          passed: false,
          // Listing the lookalikes ("а → a") shows the trick best. With no
          // known lookalike, an encoded address shows its decoded form.
          message: foundChars.isNotEmpty
              ? AppMessage(
                  AppMessageKey.homographLookalikes,
                  args: {'characters': foundChars.join(', ')},
                )
              : isEncoded
              ? AppMessage(
                  AppMessageKey.homographPunycode,
                  args: {'host': decodedHost},
                )
              : const AppMessage(AppMessageKey.homographMixedScripts),
        );
      }
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNameHomograph),
        passed: true,
        message: AppMessage(AppMessageKey.homographNone),
      );
    } catch (e) {
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNameHomograph),
        passed: false,
        message: AppMessage(AppMessageKey.homographUnavailable),
      );
    }
  }

  Future<SafetyCheckResult> checkGoogleSafeBrowsing(String url) async {
    try {
      final apiKey = await _secureStorage.read(
        key: safeBrowsingApiKeyStorageKey,
      );

      if (apiKey == null || apiKey.isEmpty) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameMalicious),
          passed: true,
          message: AppMessage(AppMessageKey.maliciousSkippedNoKey),
          skipped: true,
        );
      }

      final prefs = await SharedPreferences.getInstance();
      final today = DateTime.now().toIso8601String().split('T')[0];
      final lastReset = prefs.getString('safe_browsing_last_reset');

      if (lastReset != today) {
        await prefs.setInt('safe_browsing_request_count', 0);
        await prefs.setString('safe_browsing_last_reset', today);
      }

      final requestCount = prefs.getInt('safe_browsing_request_count') ?? 0;
      const maxRequests = 10000;

      if (requestCount >= maxRequests) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameMalicious),
          passed: true,
          message: AppMessage(AppMessageKey.maliciousDailyLimit),
        );
      }

      final apiUrl =
          'https://safebrowsing.googleapis.com/v4/threatMatches:find?key=$apiKey';

      final requestBody = {
        'client': {'clientId': 'sreeraj-qr-reader', 'clientVersion': '1.0.0'},
        'threatInfo': {
          'threatTypes': [
            'MALWARE',
            'SOCIAL_ENGINEERING',
            'UNWANTED_SOFTWARE',
            'POTENTIALLY_HARMFUL_APPLICATION',
          ],
          'platformTypes': ['ANY_PLATFORM'],
          'threatEntryTypes': ['URL'],
          'threatEntries': [
            {'url': url},
          ],
        },
      };

      final response = await _httpClient
          .post(
            Uri.parse(apiUrl),
            headers: {'Content-Type': 'application/json'},
            body: json.encode(requestBody),
          )
          .timeout(const Duration(seconds: 10));

      await prefs.setInt('safe_browsing_request_count', requestCount + 1);

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        if (data.containsKey('matches') &&
            (data['matches'] as List).isNotEmpty) {
          final threats = data['matches'] as List<dynamic>;
          final threatTypes = threats
              .map(
                (t) => (t as Map)['threatType'].toString().replaceAll('_', ' '),
              )
              .toSet()
              .join(', ');
          return SafetyCheckResult(
            checkName: const AppMessage(AppMessageKey.checkNameMalicious),
            passed: false,
            message: AppMessage(
              AppMessageKey.maliciousThreats,
              args: {'threats': threatTypes},
            ),
          );
        }
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameMalicious),
          passed: true,
          message: AppMessage(AppMessageKey.maliciousNone),
        );
      } else if (response.statusCode == 400) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameMalicious),
          passed: false,
          message: AppMessage(AppMessageKey.maliciousInvalidKey),
        );
      } else if (response.statusCode == 429) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameMalicious),
          passed: true,
          message: AppMessage(AppMessageKey.maliciousRateLimited),
        );
      } else {
        return SafetyCheckResult(
          checkName: const AppMessage(AppMessageKey.checkNameMalicious),
          passed: false,
          message: AppMessage(
            AppMessageKey.maliciousApiError,
            args: {'status': '${response.statusCode}'},
          ),
        );
      }
    } catch (e, st) {
      AppLogger.error(
        'Google Safe Browsing check error',
        error: e,
        stackTrace: st,
      );
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNameMalicious),
        passed: false,
        message: AppMessage(AppMessageKey.maliciousUnavailable),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // VirusTotal
  // ---------------------------------------------------------------------------

  /// SharedPreferences keys used by the VirusTotal check.
  static const String vtRequestCountKey = 'virustotal_request_count';
  static const String vtLastResetKey = 'virustotal_last_reset';
  static const String vtEndpointPrefKey = 'virustotal_endpoint_url';
  static const String vtDefaultEndpoint =
      'https://www.virustotal.com/api/v3/urls';
  static const int vtMaxRequestsPerDay = 500;

  Future<SafetyCheckResult> checkVirusTotal(String url) async {
    try {
      final apiKey = await _secureStorage.read(key: virusTotalApiKeyStorageKey);

      if (apiKey == null || apiKey.isEmpty) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameVirusTotal),
          passed: true,
          message: AppMessage(AppMessageKey.virusTotalSkippedNoKey),
          skipped: true,
        );
      }

      final prefs = await SharedPreferences.getInstance();
      final today = DateTime.now().toIso8601String().split('T')[0];
      final lastReset = prefs.getString(vtLastResetKey);

      if (lastReset != today) {
        await prefs.setInt(vtRequestCountKey, 0);
        await prefs.setString(vtLastResetKey, today);
      }

      final requestCount = prefs.getInt(vtRequestCountKey) ?? 0;
      if (requestCount >= vtMaxRequestsPerDay) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameVirusTotal),
          passed: true,
          message: AppMessage(AppMessageKey.virusTotalDailyLimit),
        );
      }

      final prefs2 = await SharedPreferences.getInstance();
      final endpointBase =
          prefs2.getString(vtEndpointPrefKey) ?? vtDefaultEndpoint;
      // Derive the base URL (strip trailing /urls if user copied it with path).
      final baseUrl = endpointBase.replaceAll(RegExp(r'/urls/?$'), '');

      // VirusTotal v3: look up by URL ID (url-safe base64 of the URL).
      final urlId = base64Url.encode(utf8.encode(url)).replaceAll('=', '');
      final getUri = Uri.parse('$baseUrl/urls/$urlId');

      final response = await _httpClient
          .get(
            getUri,
            headers: {'x-apikey': apiKey, 'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 10));

      await prefs.setInt(vtRequestCountKey, requestCount + 1);

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final stats =
            (data['data']?['attributes']?['last_analysis_stats'])
                as Map<String, dynamic>?;
        if (stats != null) {
          final malicious = (stats['malicious'] as int?) ?? 0;
          final suspicious = (stats['suspicious'] as int?) ?? 0;
          final flagged = malicious + suspicious;
          if (flagged > 0) {
            return SafetyCheckResult(
              checkName: const AppMessage(AppMessageKey.checkNameVirusTotal),
              passed: false,
              message: AppMessage(
                AppMessageKey.virusTotalThreats,
                args: {'engines': '$flagged'},
              ),
            );
          }
        }
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameVirusTotal),
          passed: true,
          message: AppMessage(AppMessageKey.virusTotalNone),
        );
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameVirusTotal),
          passed: false,
          message: AppMessage(AppMessageKey.virusTotalInvalidKey),
        );
      } else if (response.statusCode == 429) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameVirusTotal),
          passed: true,
          message: AppMessage(AppMessageKey.virusTotalRateLimited),
        );
      } else {
        return SafetyCheckResult(
          checkName: const AppMessage(AppMessageKey.checkNameVirusTotal),
          passed: false,
          message: AppMessage(
            AppMessageKey.virusTotalApiError,
            args: {'status': '${response.statusCode}'},
          ),
        );
      }
    } catch (e, st) {
      AppLogger.error('VirusTotal check error', error: e, stackTrace: st);
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNameVirusTotal),
        passed: false,
        message: AppMessage(AppMessageKey.virusTotalUnavailable),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // URLhaus
  // ---------------------------------------------------------------------------

  static const String urlhausEndpointPrefKey = 'urlhaus_endpoint_url';
  static const String urlhausDefaultEndpoint =
      'https://urlhaus-api.abuse.ch/v1/url/';

  Future<SafetyCheckResult> checkUrlhaus(String url) async {
    try {
      final apiKey = await _secureStorage.read(key: urlhausApiKeyStorageKey);

      if (apiKey == null || apiKey.isEmpty) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameUrlhaus),
          passed: true,
          message: AppMessage(AppMessageKey.urlhausSkippedNoKey),
          skipped: true,
        );
      }

      final prefs = await SharedPreferences.getInstance();
      final endpoint =
          prefs.getString(urlhausEndpointPrefKey) ?? urlhausDefaultEndpoint;

      final response = await _httpClient
          .post(
            Uri.parse(endpoint),
            headers: {
              'Auth-Key': apiKey,
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: 'url=${Uri.encodeComponent(url)}',
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final queryStatus = data['query_status'] as String?;

        switch (queryStatus) {
          case 'is_malware':
            final tagsList = (data['tags'] as List<dynamic>?) ?? [];
            final tags = tagsList.isEmpty
                ? 'unknown'
                : tagsList.map((t) => t.toString()).join(', ');
            return SafetyCheckResult(
              checkName: const AppMessage(AppMessageKey.checkNameUrlhaus),
              passed: false,
              message: AppMessage(
                AppMessageKey.urlhausMalware,
                args: {'tags': tags},
              ),
            );
          case 'is_online':
          case 'is_offline':
            return const SafetyCheckResult(
              checkName: AppMessage(AppMessageKey.checkNameUrlhaus),
              passed: true,
              message: AppMessage(AppMessageKey.urlhausClean),
            );
          case 'no_results':
          default:
            return const SafetyCheckResult(
              checkName: AppMessage(AppMessageKey.checkNameUrlhaus),
              passed: true,
              message: AppMessage(AppMessageKey.urlhausNotFound),
            );
        }
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameUrlhaus),
          passed: false,
          message: AppMessage(AppMessageKey.urlhausInvalidKey),
        );
      } else {
        return SafetyCheckResult(
          checkName: const AppMessage(AppMessageKey.checkNameUrlhaus),
          passed: false,
          message: AppMessage(
            AppMessageKey.urlhausApiError,
            args: {'status': '${response.statusCode}'},
          ),
        );
      }
    } catch (e, st) {
      AppLogger.error('URLhaus check error', error: e, stackTrace: st);
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNameUrlhaus),
        passed: false,
        message: AppMessage(AppMessageKey.urlhausUnavailable),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // PhishTank
  // ---------------------------------------------------------------------------

  static const String phishTankEnabledPrefKey = 'phishtank_enabled';

  Future<SafetyCheckResult> checkPhishTank(String url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool(phishTankEnabledPrefKey) ?? false;

      if (!enabled) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNamePhishTank),
          passed: true,
          message: AppMessage(AppMessageKey.phishTankSkippedDisabled),
          skipped: true,
        );
      }

      final response = await _httpClient
          .post(
            Uri.parse('https://checkurl.phishtank.com/checkurl/'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: 'url=${Uri.encodeComponent(url)}&format=json',
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final results = data['results'] as Map<String, dynamic>?;
        final inDatabase = results?['in_database'] as bool? ?? false;
        final valid = results?['valid'] as bool? ?? false;

        if (inDatabase && valid) {
          return const SafetyCheckResult(
            checkName: AppMessage(AppMessageKey.checkNamePhishTank),
            passed: false,
            message: AppMessage(AppMessageKey.phishTankPhishing),
          );
        } else if (inDatabase) {
          return const SafetyCheckResult(
            checkName: AppMessage(AppMessageKey.checkNamePhishTank),
            passed: true,
            message: AppMessage(AppMessageKey.phishTankClean),
          );
        } else {
          return const SafetyCheckResult(
            checkName: AppMessage(AppMessageKey.checkNamePhishTank),
            passed: true,
            message: AppMessage(AppMessageKey.phishTankNotInDatabase),
          );
        }
      } else {
        return SafetyCheckResult(
          checkName: const AppMessage(AppMessageKey.checkNamePhishTank),
          passed: false,
          message: AppMessage(
            AppMessageKey.phishTankApiError,
            args: {'status': '${response.statusCode}'},
          ),
        );
      }
    } catch (e, st) {
      AppLogger.error('PhishTank check error', error: e, stackTrace: st);
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNamePhishTank),
        passed: false,
        message: AppMessage(AppMessageKey.phishTankUnavailable),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // OpenPhish (offline feed cache)
  // ---------------------------------------------------------------------------

  static const String openPhishEnabledPrefKey = 'openphish_enabled';
  static const String _openPhishFeedCacheKey = 'openphish_feed_cache';
  static const String _openPhishTimestampKey = 'openphish_feed_timestamp';
  static const String _openPhishFeedUrl = 'https://openphish.com/feed.txt';
  static const int _openPhishCacheTtlHours = 12;

  /// Downloads and caches the OpenPhish community feed.
  ///
  /// Returns the number of URLs in the refreshed feed, or -1 on failure.
  Future<int> refreshOpenPhishFeed() async {
    try {
      final response = await _httpClient
          .get(Uri.parse(_openPhishFeedUrl))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return -1;

      final lines = response.body
          .split('\n')
          .map((l) => l.trim().toLowerCase())
          .where((l) => l.isNotEmpty)
          .toList();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_openPhishFeedCacheKey, json.encode(lines));
      await prefs.setString(
        _openPhishTimestampKey,
        DateTime.now().toIso8601String(),
      );
      return lines.length;
    } catch (_) {
      return -1;
    }
  }

  Future<SafetyCheckResult> checkOpenPhish(String url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool(openPhishEnabledPrefKey) ?? false;

      if (!enabled) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameOpenPhish),
          passed: true,
          message: AppMessage(AppMessageKey.openPhishSkippedDisabled),
          skipped: true,
        );
      }

      // Refresh feed if stale or missing.
      final cachedJson = prefs.getString(_openPhishFeedCacheKey);
      final timestampStr = prefs.getString(_openPhishTimestampKey);
      final cacheAge = timestampStr != null
          ? DateTime.now().difference(DateTime.parse(timestampStr))
          : const Duration(days: 999);

      List<String> feed;
      if (cachedJson == null || cacheAge.inHours >= _openPhishCacheTtlHours) {
        final count = await refreshOpenPhishFeed();
        if (count < 0) {
          if (cachedJson == null) {
            return const SafetyCheckResult(
              checkName: AppMessage(AppMessageKey.checkNameOpenPhish),
              passed: true,
              message: AppMessage(AppMessageKey.openPhishFeedStale),
            );
          }
          // Use stale cache rather than skip entirely.
          feed = (json.decode(cachedJson) as List<dynamic>)
              .map((e) => e.toString())
              .toList();
        } else {
          final fresh = prefs.getString(_openPhishFeedCacheKey) ?? '[]';
          feed = (json.decode(fresh) as List<dynamic>)
              .map((e) => e.toString())
              .toList();
        }
      } else {
        feed = (json.decode(cachedJson) as List<dynamic>)
            .map((e) => e.toString())
            .toList();
      }

      // Normalise: scheme + host + path, lowercase, no trailing slash.
      final uri = Uri.tryParse(url);
      final normalised = uri != null
          ? '${uri.scheme}://${uri.host}${uri.path}'.toLowerCase().replaceAll(
              RegExp(r'/$'),
              '',
            )
          : url.toLowerCase();

      if (feed.any((entry) => entry.contains(normalised))) {
        return const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameOpenPhish),
          passed: false,
          message: AppMessage(AppMessageKey.openPhishPhishing),
        );
      }

      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNameOpenPhish),
        passed: true,
        message: AppMessage(AppMessageKey.openPhishClean),
      );
    } catch (e, st) {
      AppLogger.error('OpenPhish check error', error: e, stackTrace: st);
      return const SafetyCheckResult(
        checkName: AppMessage(AppMessageKey.checkNameOpenPhish),
        passed: false,
        message: AppMessage(AppMessageKey.openPhishUnavailable),
      );
    }
  }
}

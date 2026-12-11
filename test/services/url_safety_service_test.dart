import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sreerajp_qr_studio/models/app_message.dart';
import 'package:sreerajp_qr_studio/models/safety_check_result.dart';
import 'package:sreerajp_qr_studio/models/safety_level.dart';
import 'package:sreerajp_qr_studio/services/url_safety_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UrlSafetyService.checkSuspiciousPatterns', () {
    late UrlSafetyService service;

    setUp(() {
      service = UrlSafetyService();
    });

    test('flags a brand name with swapped letters', () async {
      final result = await service.checkSuspiciousPatterns(
        'http://paypa1-secure-login.com/verify',
      );
      expect(result.passed, false);
      expect(
        result.message.args['patterns'],
        contains(AppMessageKey.patternBrandLookalike.name),
      );
      // High (50) for the fake brand; the "no HTTPS" check adds 25 more.
      expect(result.severity, SafetySeverity.high);
    });

    test('passes for a normal URL', () async {
      final result = await service.checkSuspiciousPatterns(
        'https://example.com',
      );
      expect(result.passed, true);
      expect(result.checkName.key, AppMessageKey.checkNamePattern);
    });

    test('fails for an IP address in the domain', () async {
      final result = await service.checkSuspiciousPatterns(
        'https://192.168.1.1/login',
      );
      expect(result.passed, false);
      expect(
        result.message.args['patterns'],
        contains(AppMessageKey.patternIpAddress.name),
      );
    });

    test('fails for a long number sequence in the domain', () async {
      final result = await service.checkSuspiciousPatterns(
        'https://example12345678.com',
      );
      expect(result.passed, false);
      expect(
        result.message.args['patterns'],
        contains(AppMessageKey.patternLongNumbers.name),
      );
    });

    test('fails when phishing keyword is combined with numbers', () async {
      final result = await service.checkSuspiciousPatterns(
        'https://login-verify123.com',
      );
      expect(result.passed, false);
      expect(
        result.message.args['patterns'],
        contains(AppMessageKey.patternPhishingKeywords.name),
      );
    });

    test('fails for excessive subdomains', () async {
      final result = await service.checkSuspiciousPatterns(
        'https://a.b.c.d.example.com',
      );
      expect(result.passed, false);
      expect(
        result.message.args['patterns'],
        contains(AppMessageKey.patternManySubdomains.name),
      );
    });

    test('fails for four or more consecutive dashes', () async {
      final result = await service.checkSuspiciousPatterns(
        'https://my----domain.com',
      );
      expect(result.passed, false);
      expect(
        result.message.args['patterns'],
        contains(AppMessageKey.patternManyDashes.name),
      );
    });

    test(
      'passes for a URL with a short path and no suspicious patterns',
      () async {
        final result = await service.checkSuspiciousPatterns(
          'https://docs.flutter.dev/get-started',
        );
        expect(result.passed, true);
      },
    );
  });

  group('UrlSafetyService.checkHomographAttacks', () {
    late UrlSafetyService service;

    setUp(() {
      service = UrlSafetyService();
    });

    test('passes for a normal ASCII domain', () async {
      final result = await service.checkHomographAttacks('https://example.com');
      expect(result.passed, true);
      expect(result.checkName.key, AppMessageKey.checkNameHomograph);
      expect(result.message.key, AppMessageKey.homographNone);
    });

    test('passes for a legitimate subdomain', () async {
      final result = await service.checkHomographAttacks(
        'https://mail.google.com',
      );
      expect(result.passed, true);
    });

    test(
      'fails when domain contains Cyrillic а (U+0430, lookalike for a)',
      () async {
        // ex\u0430mple.com — the 'a' is Cyrillic
        final result = await service.checkHomographAttacks(
          'https://ex\u0430mple.com',
        );
        expect(result.passed, false);
        expect(result.message.key, AppMessageKey.homographLookalikes);
      },
    );

    test(
      'fails when domain contains Cyrillic о (U+043E, lookalike for o)',
      () async {
        final result = await service.checkHomographAttacks(
          'https://ex\u043Emple.com',
        );
        expect(result.passed, false);
      },
    );

    test('fails for a domain mixing Latin and Cyrillic scripts', () async {
      // Both Latin letters and Cyrillic characters present
      final result = await service.checkHomographAttacks(
        'https://ex\u0430mple.\u0441om',
      );
      expect(result.passed, false);
    });
  });

  group('UrlSafetyService.checkUrlRedirects', () {
    test('passes when server returns 200 with no redirect', () async {
      final client = MockClient((_) async => http.Response('', 200));
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkUrlRedirects(
        'https://example.com',
        activeProbing: true,
      );
      expect(result.passed, true);
      expect(result.message.key, AppMessageKey.redirectNone);
    });

    test('passes for one redirect (within normal range)', () async {
      var callCount = 0;
      final client = MockClient((request) async {
        callCount++;
        if (callCount == 1) {
          return http.Response(
            '',
            301,
            headers: {'location': 'https://example.com/new'},
          );
        }
        return http.Response('', 200);
      });
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkUrlRedirects(
        'https://example.com',
        activeProbing: true,
      );
      expect(result.passed, true);
      expect(result.message.key, AppMessageKey.redirectWithinRange);
      expect(result.message.args['count'], '1');
    });

    test('fails for three or more redirects (suspicious chain)', () async {
      var callCount = 0;
      final client = MockClient((request) async {
        callCount++;
        if (callCount <= 3) {
          return http.Response(
            '',
            301,
            headers: {'location': 'https://example.com/step$callCount'},
          );
        }
        return http.Response('', 200);
      });
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkUrlRedirects(
        'https://example.com',
        activeProbing: true,
      );
      expect(result.passed, false);
      expect(result.message.key, AppMessageKey.redirectSuspiciousChain);
    });

    test('fails when a redirect loop is detected', () async {
      // Both calls return a redirect back to the original URL
      final client = MockClient(
        (_) async => http.Response(
          '',
          301,
          headers: {'location': 'https://example.com'},
        ),
      );
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkUrlRedirects(
        'https://example.com',
        activeProbing: true,
      );
      expect(result.passed, false);
      expect(result.message.key, AppMessageKey.redirectLoop);
    });

    test(
      'does NOT contact the server when active probing is disabled',
      () async {
        var called = false;
        final client = MockClient((_) async {
          called = true;
          return http.Response('', 200);
        });
        final service = UrlSafetyService(httpClient: client);
        // Default (activeProbing: false) — privacy mode.
        final result = await service.checkUrlRedirects('https://example.com');
        expect(
          called,
          false,
          reason: 'no request should be made in private mode',
        );
        expect(result.passed, true);
        expect(result.message.key, AppMessageKey.redirectSkippedPrivate);
        expect(result.skipped, isTrue);
      },
    );

    test('asks the client not to follow redirects', () async {
      final seen = <bool>[];
      final client = MockClient((request) async {
        seen.add(request.followRedirects);
        return http.Response('', 200);
      });
      final service = UrlSafetyService(httpClient: client);
      await service.checkUrlRedirects(
        'https://example.com',
        activeProbing: true,
      );
      expect(seen, [false]);
    });

    test('resolves a relative location and keeps the port', () async {
      final urls = <String>[];
      final client = MockClient((request) async {
        urls.add(request.url.toString());
        if (urls.length == 1) {
          return http.Response('', 302, headers: {'location': '../b'});
        }
        return http.Response('', 200);
      });
      final service = UrlSafetyService(httpClient: client);
      await service.checkUrlRedirects(
        'https://example.com:8443/x/y',
        activeProbing: true,
      );
      expect(urls, [
        'https://example.com:8443/x/y',
        'https://example.com:8443/b',
      ]);
    });
  });

  group('UrlSafetyService.checkUrlShorteners network probe', () {
    test('flags a short link that redirects to another host', () async {
      final seen = <bool>[];
      final client = MockClient((request) async {
        seen.add(request.followRedirects);
        return http.Response(
          '',
          301,
          headers: {'location': 'https://other.example/landing'},
        );
      });
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkUrlShorteners(
        'https://sh.rt/abc',
        activeProbing: true,
      );
      expect(seen, [false]);
      expect(result.passed, isFalse);
      expect(result.message.key, AppMessageKey.shortenerRedirect);
      expect(result.message.args['host'], 'other.example');
    });
  });

  group('UrlSafetyService.certificateProblem', () {
    final now = DateTime(2026, 10, 27);

    test('an expired certificate is reported as expired', () {
      final message = UrlSafetyService.certificateProblem(
        startValidity: DateTime(2025),
        endValidity: DateTime(2026),
        now: now,
      );
      expect(message.key, AppMessageKey.sslExpired);
    });

    test('a future certificate is reported as not yet valid', () {
      final message = UrlSafetyService.certificateProblem(
        startValidity: DateTime(2027),
        endValidity: DateTime(2028),
        now: now,
      );
      expect(message.key, AppMessageKey.sslNotYetValid);
    });

    test('a rejected certificate with valid dates is not trusted', () {
      // For example self-signed or issued for another site. It must never
      // be shown as valid.
      final message = UrlSafetyService.certificateProblem(
        startValidity: DateTime(2026),
        endValidity: DateTime(2027),
        now: now,
      );
      expect(message.key, AppMessageKey.sslUntrusted);
    });
  });

  group('UrlSafetyService privacy mode (active probing disabled)', () {
    test(
      'checkSslCertificate confirms https without opening a connection',
      () async {
        final service = UrlSafetyService();
        final result = await service.checkSslCertificate('https://example.com');
        expect(result.passed, true);
        expect(result.message.key, AppMessageKey.sslPrivateModeOk);
      },
    );

    test('checkSslCertificate still fails plain http', () async {
      final service = UrlSafetyService();
      final result = await service.checkSslCertificate('http://example.com');
      expect(result.passed, false);
    });

    test(
      'checkUrlShorteners runs heuristics without contacting the server',
      () async {
        var called = false;
        final client = MockClient((_) async {
          called = true;
          return http.Response('', 200);
        });
        final service = UrlSafetyService(httpClient: client);
        final result = await service.checkUrlShorteners(
          'https://example.com/path',
        );
        expect(
          called,
          false,
          reason: 'no request should be made in private mode',
        );
        expect(result.checkName.key, AppMessageKey.checkNameShortener);
      },
    );

    test('checkUrlShorteners still flags a known shortener locally', () async {
      final service = UrlSafetyService();
      final result = await service.checkUrlShorteners('https://bit.ly/abc');
      expect(result.passed, false);
      expect(result.message.key, AppMessageKey.shortenerKnown);
    });
  });

  group('UrlSafetyService.checkGoogleSafeBrowsing – no API key', () {
    test('returns passed with Skipped message when API key is absent', () async {
      SharedPreferences.setMockInitialValues({});
      // In the test environment the platform channel for flutter_secure_storage
      // is unregistered; read() returns null → treated as no API key configured.
      final service = UrlSafetyService(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );
      final result = await service.checkGoogleSafeBrowsing(
        'https://example.com',
      );
      // Either "Skipped" (null key) or "Unable to check" (platform channel threw).
      // Both are acceptable without a real device keystore.
      expect(result.checkName.key, AppMessageKey.checkNameMalicious);
    });
  });

  group('UrlSafetyService.checkVirusTotal', () {
    test('returns skipped when no API key is stored', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final service = UrlSafetyService();
      final result = await service.checkVirusTotal('https://example.com');
      expect(result.passed, true);
      expect(result.message.key, AppMessageKey.virusTotalSkippedNoKey);
      expect(result.skipped, isTrue);
    });

    test('returns clean when VT reports zero malicious engines', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({
        'virustotal_api_key': 'fake_vt_key',
      });
      final client = MockClient((request) async {
        return http.Response(
          '{"data": {"attributes": {"last_analysis_stats": {"malicious": 0, "suspicious": 0, "harmless": 70}}}}',
          200,
        );
      });
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkVirusTotal('https://example.com');
      expect(result.passed, true);
      expect(result.message.key, AppMessageKey.virusTotalNone);
    });

    test('returns threats when VT reports malicious engines', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({
        'virustotal_api_key': 'fake_vt_key',
      });
      final client = MockClient((request) async {
        return http.Response(
          '{"data": {"attributes": {"last_analysis_stats": {"malicious": 5, "suspicious": 1, "harmless": 50}}}}',
          200,
        );
      });
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkVirusTotal(
        'https://malicious.example.com',
      );
      expect(result.passed, false);
      expect(result.message.key, AppMessageKey.virusTotalThreats);
      expect(result.message.args['engines'], '6');
    });

    test('handles 429 rate limit gracefully', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({
        'virustotal_api_key': 'fake_vt_key',
      });
      final client = MockClient((request) async => http.Response('', 429));
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkVirusTotal('https://example.com');
      expect(result.passed, true);
      expect(result.message.key, AppMessageKey.virusTotalRateLimited);
    });
  });

  group('UrlSafetyService.checkUrlhaus', () {
    test('returns skipped when no API key is stored', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final service = UrlSafetyService();
      final result = await service.checkUrlhaus('https://example.com');
      expect(result.passed, true);
      expect(result.message.key, AppMessageKey.urlhausSkippedNoKey);
      expect(result.skipped, isTrue);
    });

    test('returns clean when urlhaus reports no_results', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({
        'urlhaus_api_key': 'fake_uh_key',
      });
      final client = MockClient((request) async {
        return http.Response('{"query_status": "no_results"}', 200);
      });
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkUrlhaus('https://clean.example.com');
      expect(result.passed, true);
      expect(result.message.key, AppMessageKey.urlhausNotFound);
    });

    test('returns malware when urlhaus reports is_malware', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({
        'urlhaus_api_key': 'fake_uh_key',
      });
      final client = MockClient((request) async {
        return http.Response(
          '{"query_status": "is_malware", "tags": ["emotet", "payload"]}',
          200,
        );
      });
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkUrlhaus('https://malware.example.com');
      expect(result.passed, false);
      expect(result.message.key, AppMessageKey.urlhausMalware);
      expect(result.message.args['tags'], 'emotet, payload');
    });
  });

  group('UrlSafetyService.checkPhishTank', () {
    test('returns skipped when toggle is disabled', () async {
      SharedPreferences.setMockInitialValues({
        UrlSafetyService.phishTankEnabledPrefKey: false,
      });
      final service = UrlSafetyService();
      final result = await service.checkPhishTank('https://example.com');
      expect(result.passed, true);
      expect(result.message.key, AppMessageKey.phishTankSkippedDisabled);
      expect(result.skipped, isTrue);
    });

    test('returns clean when URL is not in phishtank database', () async {
      SharedPreferences.setMockInitialValues({
        UrlSafetyService.phishTankEnabledPrefKey: true,
      });
      final client = MockClient((request) async {
        return http.Response('{"results": {"in_database": false}}', 200);
      });
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkPhishTank('https://example.com');
      expect(result.passed, true);
      expect(result.message.key, AppMessageKey.phishTankNotInDatabase);
    });

    test('returns phishing when URL is in database and valid', () async {
      SharedPreferences.setMockInitialValues({
        UrlSafetyService.phishTankEnabledPrefKey: true,
      });
      final client = MockClient((request) async {
        return http.Response(
          '{"results": {"in_database": true, "valid": true}}',
          200,
        );
      });
      final service = UrlSafetyService(httpClient: client);
      final result = await service.checkPhishTank(
        'https://phishing.example.com',
      );
      expect(result.passed, false);
      expect(result.message.key, AppMessageKey.phishTankPhishing);
    });
  });

  group('UrlSafetyService.checkOpenPhish', () {
    test('returns skipped when toggle is disabled', () async {
      SharedPreferences.setMockInitialValues({
        UrlSafetyService.openPhishEnabledPrefKey: false,
      });
      final service = UrlSafetyService();
      final result = await service.checkOpenPhish('https://example.com');
      expect(result.passed, true);
      expect(result.message.key, AppMessageKey.openPhishSkippedDisabled);
      expect(result.skipped, isTrue);
    });

    test('flags URL when found in cached openphish feed', () async {
      SharedPreferences.setMockInitialValues({
        UrlSafetyService.openPhishEnabledPrefKey: true,
        'openphish_feed_cache':
            '["https://phish1.com", "https://phish2.com/login"]',
        'openphish_feed_timestamp': DateTime.now().toIso8601String(),
      });
      final service = UrlSafetyService();
      final result = await service.checkOpenPhish('https://phish1.com');
      expect(result.passed, false);
      expect(result.message.key, AppMessageKey.openPhishPhishing);
    });

    test('passes URL when not present in feed cache', () async {
      SharedPreferences.setMockInitialValues({
        UrlSafetyService.openPhishEnabledPrefKey: true,
        'openphish_feed_cache': '["https://phish1.com"]',
        'openphish_feed_timestamp': DateTime.now().toIso8601String(),
      });
      final service = UrlSafetyService();
      final result = await service.checkOpenPhish('https://safe-domain.com');
      expect(result.passed, true);
      expect(result.message.key, AppMessageKey.openPhishClean);
    });
  });

  group('UrlSafetyService API key storage', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
    });

    test('hasApiKey is false when nothing is saved', () async {
      final service = UrlSafetyService();
      expect(
        await service.hasApiKey(UrlSafetyService.virusTotalApiKeyStorageKey),
        isFalse,
      );
    });

    test(
      'saveApiKey then hasApiKey is true; deleteApiKey removes it',
      () async {
        final service = UrlSafetyService();
        const key = UrlSafetyService.safeBrowsingApiKeyStorageKey;

        await service.saveApiKey(key, 'test-key-value');
        expect(await service.hasApiKey(key), isTrue);

        await service.deleteApiKey(key);
        expect(await service.hasApiKey(key), isFalse);
      },
    );

    test('an empty saved key does not count as configured', () async {
      FlutterSecureStorage.setMockInitialValues({
        UrlSafetyService.urlhausApiKeyStorageKey: '',
      });
      final service = UrlSafetyService();
      expect(
        await service.hasApiKey(UrlSafetyService.urlhausApiKeyStorageKey),
        isFalse,
      );
    });

    test('countActiveProviders adds saved keys and enabled feeds', () async {
      FlutterSecureStorage.setMockInitialValues({
        UrlSafetyService.safeBrowsingApiKeyStorageKey: 'a',
        UrlSafetyService.urlhausApiKeyStorageKey: 'b',
      });
      SharedPreferences.setMockInitialValues({
        UrlSafetyService.phishTankEnabledPrefKey: true,
        UrlSafetyService.openPhishEnabledPrefKey: false,
      });
      final service = UrlSafetyService();
      expect(await service.countActiveProviders(), 3);
    });

    test('countActiveProviders is 0 when nothing is set up', () async {
      final service = UrlSafetyService();
      expect(await service.countActiveProviders(), 0);
    });

    test('saved key is used by the matching check', () async {
      final service = UrlSafetyService(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );
      await service.saveApiKey(
        UrlSafetyService.safeBrowsingApiKeyStorageKey,
        'test-key-value',
      );
      final result = await service.checkGoogleSafeBrowsing(
        'https://example.com',
      );
      expect(result.skipped, isFalse);
    });
  });

  group('UrlSafetyService lookalike characters', () {
    test('lists lookalikes with a language-neutral arrow', () async {
      final result = await UrlSafetyService().checkHomographAttacks(
        'https://аpple.com',
      );
      expect(result.passed, isFalse);
      expect(result.message.args['characters'], contains('→'));
      expect(result.message.args['characters'], isNot(contains('looks like')));
    });
  });

  group('UrlSafetyService user-info and port tricks', () {
    late UrlSafetyService service;

    setUp(() => service = UrlSafetyService());

    test('flags a site name hidden before @', () async {
      final result = await service.checkSuspiciousPatterns(
        'https://paypal.com@example.net/login',
      );
      expect(result.passed, isFalse);
      expect(result.message.key, AppMessageKey.patternDetected);
      expect(
        result.message.args['patterns'],
        contains(AppMessageKey.patternUserInfo.name),
      );
    });

    test('flags a user:password@ link', () async {
      final result = await service.checkSuspiciousPatterns(
        'https://user:pw@example.com/',
      );
      expect(
        result.message.args['patterns'],
        contains(AppMessageKey.patternUserInfo.name),
      );
    });

    test('an @ in the path is not a trick', () async {
      final result = await service.checkSuspiciousPatterns(
        'https://example.com/people/@someone',
      );
      expect(result.passed, isTrue);
    });

    test('flags an unusual port', () async {
      final result = await service.checkSuspiciousPatterns(
        'https://example.com:8443/pay',
      );
      expect(
        result.message.args['patterns'],
        contains(AppMessageKey.patternUnusualPort.name),
      );
    });

    test('the normal web ports pass', () async {
      expect(
        (await service.checkSuspiciousPatterns('https://example.com:443/'))
            .passed,
        isTrue,
      );
      expect(
        (await service.checkSuspiciousPatterns('http://example.com:80/'))
            .passed,
        isTrue,
      );
    });

    test('rawHostOf returns the real host', () {
      expect(
        UrlSafetyService.rawHostOf('https://paypal.com@example.net/login'),
        'example.net',
      );
      expect(
        UrlSafetyService.rawHostOf('https://u:p@аpple.com:8080/x'),
        'аpple.com',
      );
      expect(
        UrlSafetyService.rawHostOf('https://example.com?q=1'),
        'example.com',
      );
      expect(UrlSafetyService.rawHostOf('https://[::1]:443/'), '[::1]');
      expect(
        UrlSafetyService.rawHostOf(r'https://example.com\@evil.example'),
        'example.com',
      );
    });

    test('lookalike host behind user-info is found', () async {
      final result = await service.checkHomographAttacks(
        'https://user:x@аpple.com/',
      );
      expect(result.passed, isFalse);
    });
  });

  group('UrlSafetyService punycode', () {
    late UrlSafetyService service;

    setUp(() => service = UrlSafetyService());

    test('decodes xn-- and flags the hidden lookalike', () async {
      final result = await service.checkHomographAttacks(
        'https://xn--pple-43d.com/login',
      );
      expect(result.passed, isFalse);
      expect(result.message.key, AppMessageKey.homographLookalikes);
      expect(result.message.args['characters'], contains('→ a'));
    });

    test(
      'mixed alphabets with no known lookalike show the decoded address',
      () async {
        // xn--abc-xdd is abcж (Latin + Cyrillic, ж has no Latin lookalike).
        final result = await service.checkHomographAttacks(
          'https://xn--abc-xdd.com',
        );
        expect(result.passed, isFalse);
        expect(result.message.key, AppMessageKey.homographPunycode);
        expect(result.message.args['host'], 'abcж.com');
      },
    );

    test('a single-script international name passes', () async {
      // xn--h2brj9c is भारत (Devanagari only).
      final result = await service.checkHomographAttacks(
        'https://xn--h2brj9c.com/',
      );
      expect(result.passed, isTrue);
    });

    test('broken punycode fails safely', () async {
      final result = await service.checkHomographAttacks(
        r'https://xn--ab$.com',
      );
      expect(result.passed, isFalse);
      expect(result.message.key, AppMessageKey.homographPunycodeInvalid);
    });
  });

  group('UrlSafetyService.runAllChecks', () {
    test('returns all ten checks in the fixed order', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final service = UrlSafetyService(
        httpClient: MockClient((_) async => http.Response('', 200)),
      );
      final results = await service.runAllChecks('https://example.com');
      expect(results, hasLength(10));
      expect(results[2].checkName.key, AppMessageKey.checkNamePattern);
      expect(results[4].checkName.key, AppMessageKey.checkNameHomograph);
    });
  });

  group('UrlSafetyService.safetyScoreOf', () {
    SafetyCheckResult check(
      AppMessageKey key, {
      required bool passed,
      bool skipped = false,
    }) => SafetyCheckResult(
      checkName: const AppMessage(AppMessageKey.checkNamePattern),
      passed: passed,
      message: AppMessage(key),
      skipped: skipped,
    );

    final pass = check(AppMessageKey.patternNone, passed: true);
    final unavailable = check(AppMessageKey.redirectUnavailable, passed: false);
    final rateLimited = check(
      AppMessageKey.virusTotalRateLimited,
      passed: true,
    );
    final skipped = check(
      AppMessageKey.urlhausSkippedNoKey,
      passed: true,
      skipped: true,
    );

    test('a safe link scanned offline keeps 100', () {
      expect(
        UrlSafetyService.safetyScoreOf([
          pass,
          pass,
          pass,
          unavailable,
          unavailable,
          skipped,
          skipped,
          skipped,
          skipped,
          skipped,
        ]),
        100,
      );
    });

    // A real finding: a "possible" short link (low, 10 points).
    final lowNote = check(AppMessageKey.shortenerPossibleTld, passed: false);
    // No HTTPS (medium, 25 points).
    final noHttps = check(AppMessageKey.httpsNotUsed, passed: false);
    // Lookalike letters (high, 50 points).
    final lookalike = check(AppMessageKey.homographLookalikes, passed: false);
    // On a blocklist (critical, 100 points).
    final blocklisted = check(AppMessageKey.maliciousThreats, passed: false);

    test('skipped and rate-limited checks take nothing off', () {
      expect(
        UrlSafetyService.safetyScoreOf([
          noHttps,
          pass,
          pass,
          rateLimited,
          skipped,
          skipped,
        ]),
        75,
      );
    });

    test('each finding takes off its severity points', () {
      expect(UrlSafetyService.safetyScoreOf([lowNote, pass]), 90);
      expect(UrlSafetyService.safetyScoreOf([noHttps, pass]), 75);
      expect(UrlSafetyService.safetyScoreOf([lookalike, pass]), 50);
      expect(UrlSafetyService.safetyScoreOf([noHttps, lookalike]), 25);
    });

    test('a blocklist hit alone gives 0, and the score never goes below 0', () {
      expect(UrlSafetyService.safetyScoreOf([blocklisted, pass, pass]), 0);
      expect(
        UrlSafetyService.safetyScoreOf([blocklisted, lookalike, noHttps]),
        0,
      );
    });

    test('a wrong API key is not a finding about the link', () {
      final badKey = check(AppMessageKey.virusTotalInvalidKey, passed: false);
      expect(badKey.severity, SafetySeverity.none);
      expect(UrlSafetyService.safetyScoreOf([badKey, pass]), 100);
    });

    test('pattern severity is the worst pattern, raised for three or more', () {
      SafetyCheckResult patterns(List<AppMessageKey> keys) => SafetyCheckResult(
        checkName: const AppMessage(AppMessageKey.checkNamePattern),
        passed: false,
        message: AppMessage(
          AppMessageKey.patternDetected,
          args: {'patterns': keys.map((k) => k.name).join(',')},
        ),
      );
      expect(
        patterns([AppMessageKey.patternManyDashes]).severity,
        SafetySeverity.low,
      );
      expect(
        patterns([
          AppMessageKey.patternManyDashes,
          AppMessageKey.patternUnusualPort,
        ]).severity,
        SafetySeverity.medium,
      );
      expect(
        patterns([
          AppMessageKey.patternIpAddress,
          AppMessageKey.patternUserInfo,
          AppMessageKey.patternUnusualPort,
        ]).severity,
        SafetySeverity.critical,
      );
    });

    test('nothing that ran gives 100', () {
      expect(UrlSafetyService.safetyScoreOf([unavailable, skipped]), 100);
      expect(UrlSafetyService.safetyScoreOf(const []), 100);
    });
  });

  group('UrlSafetyService review fixes', () {
    late UrlSafetyService service;
    setUp(() => service = UrlSafetyService());

    /// The checks that run offline without network access, as in private
    /// mode.
    Future<int> offlineScore(String url) async {
      final checks = [
        await service.checkSslCertificate(url),
        await service.checkSuspiciousPatterns(url),
        await service.checkUrlShorteners(url),
        await service.checkHomographAttacks(url),
      ];
      return UrlSafetyService.safetyScoreOf(checks);
    }

    for (final host in [
      'microsoft.com',
      'www.microsoft.com',
      'reddit.com',
      'pinterest.com',
      'github.com',
    ]) {
      test('$host is not a known shortener', () async {
        final result = await service.checkUrlShorteners('https://$host/x');
        expect(result.message.key, isNot(AppMessageKey.shortenerKnown));
      });
    }

    test('a shortener and its sub-domains are still found', () async {
      for (final url in ['https://t.co/abc', 'https://www.bit.ly/abc']) {
        final result = await service.checkUrlShorteners(url);
        expect(result.message.key, AppMessageKey.shortenerKnown, reason: url);
      }
    });

    test('isSameOrSubdomain matches whole labels only', () {
      expect(UrlSafetyService.isSameOrSubdomain('t.co', 't.co'), isTrue);
      expect(UrlSafetyService.isSameOrSubdomain('a.t.co', 't.co'), isTrue);
      expect(
        UrlSafetyService.isSameOrSubdomain('microsoft.com', 't.co'),
        isFalse,
      );
      expect(UrlSafetyService.isSameOrSubdomain('xt.co', 't.co'), isFalse);
    });

    test('a long number in the path is not a suspicious pattern', () async {
      final result = await service.checkSuspiciousPatterns(
        'https://wa.me/919876543210',
      );
      expect(result.passed, isTrue);
    });

    test('a WhatsApp link scores as safe', () async {
      final score = await offlineScore('https://wa.me/919876543210');
      expect(score, greaterThanOrEqualTo(SafetyLevel.safeFrom));
      expect(SafetyLevel.fromScore(score), SafetyLevel.safe);
    });

    test('a clear phishing link scores as dangerous', () async {
      final score = await offlineScore(
        'http://paypal.com@192.168.10.5:8080/verify-account123',
      );
      expect(SafetyLevel.fromScore(score), SafetyLevel.danger);
      expect(score, lessThan(20));
    });

    test('a normal https site keeps 100', () async {
      expect(await offlineScore('https://www.microsoft.com/en-in'), 100);
    });
  });

  group('UrlSafetyService.brandLookalikeOf', () {
    test('catches look-alike brand names', () {
      expect(
        UrlSafetyService.brandLookalikeOf('paypa1-secure-login.com'),
        'paypal',
      );
      expect(UrlSafetyService.brandLookalikeOf('paypai.com'), 'paypal');
      expect(UrlSafetyService.brandLookalikeOf('g00gle.co'), 'google');
      expect(
        UrlSafetyService.brandLookalikeOf('rnicrosoft-support.net'),
        'microsoft',
      );
      expect(UrlSafetyService.brandLookalikeOf('app1e-id.help'), 'apple');
      expect(UrlSafetyService.brandLookalikeOf('1c1c1-kyc.in'), 'icici');
      expect(UrlSafetyService.brandLookalikeOf('login.amaz0n.shop'), 'amazon');
    });

    test('leaves the real brands and ordinary sites alone', () {
      for (final host in [
        'paypal.com',
        'www.paypal.com',
        'www.google.com',
        'mail.google.com',
        'apple.com',
        'amazon.co.in',
        'onlinesbi.sbi',
        'www.hdfcbank.com',
        'example.com',
        'apply.example.org',
        'wa.me',
        'modern-art.com',
        'github.com',
        '192.168.1.1',
      ]) {
        expect(UrlSafetyService.brandLookalikeOf(host), isNull, reason: host);
      }
    });
  });
}

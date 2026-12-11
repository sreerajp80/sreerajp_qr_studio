import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sreerajp_qr_studio/models/app_message.dart';
import 'package:sreerajp_qr_studio/models/code_content_type.dart';
import 'package:sreerajp_qr_studio/models/safety_check_result.dart';
import 'package:sreerajp_qr_studio/providers/scan_provider.dart';
import 'package:sreerajp_qr_studio/services/url_safety_service.dart';

/// Safety service whose results arrive only when the test says so.
class _ControlledSafetyService extends UrlSafetyService {
  final Map<String, Completer<List<SafetyCheckResult>>> pending = {};

  @override
  Future<bool> isActiveProbingEnabled() async => false;

  @override
  Future<List<SafetyCheckResult>> runAllChecks(String url) {
    final completer = Completer<List<SafetyCheckResult>>();
    pending[url] = completer;
    return completer.future;
  }
}

SafetyCheckResult _result({required bool passed}) => SafetyCheckResult(
  checkName: const AppMessage(AppMessageKey.checkNamePattern),
  passed: passed,
  message: const AppMessage(AppMessageKey.patternNone),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ScanProvider safety results', () {
    test('a late result from an older scan is dropped', () async {
      final safety = _ControlledSafetyService();
      final provider = ScanProvider(urlSafetyService: safety);
      const linkA = 'https://a.example/';
      const linkB = 'https://b.example/';

      provider.setScanResult(linkA, CodeContentType.url);
      final checkA = provider.checkUrlSafety(linkA);
      await Future<void>.delayed(Duration.zero);

      // The user goes back and scans B before A's checks finish.
      provider.clearScan();
      provider.setScanResult(linkB, CodeContentType.url);
      final checkB = provider.checkUrlSafety(linkB);
      await Future<void>.delayed(Duration.zero);

      // B fails, then A (safe) finishes last.
      safety.pending[linkB]!.complete([_result(passed: false)]);
      await checkB;
      safety.pending[linkA]!.complete([_result(passed: true)]);
      await checkA;

      expect(provider.scanResult, linkB);
      expect(provider.isSafeUrl, isFalse);
      expect(provider.safetyChecks.single.passed, isFalse);
      expect(provider.isLoading, isFalse);
      provider.dispose();
    });

    test('a result that lands after clearScan is dropped', () async {
      final safety = _ControlledSafetyService();
      final provider = ScanProvider(urlSafetyService: safety);
      const link = 'https://a.example/';

      provider.setScanResult(link, CodeContentType.url);
      final check = provider.checkUrlSafety(link);
      await Future<void>.delayed(Duration.zero);
      provider.clearScan();
      safety.pending[link]!.complete([_result(passed: true)]);
      await check;

      expect(provider.safetyChecks, isEmpty);
      expect(provider.domSandboxResult, isNull);
      provider.dispose();
    });
  });

  group('ScanProvider checkUrlSafety score', () {
    // The failing check is a plain finding (medium, 25 points).
    test('returns 100 minus the points of each finding', () async {
      final safety = _ControlledSafetyService();
      final provider = ScanProvider(urlSafetyService: safety);
      const link = 'https://a.example/';

      provider.setScanResult(link, CodeContentType.url);
      final check = provider.checkUrlSafety(link);
      await Future<void>.delayed(Duration.zero);
      safety.pending[link]!.complete([
        _result(passed: true),
        _result(passed: false),
      ]);

      expect(await check, 75);
      expect(provider.currentSafetyScore, 75);
      expect(provider.createScanRecord()!.safetyScore, 75);
      provider.dispose();
    });

    test('a check that could not finish does not lower the score', () async {
      final safety = _ControlledSafetyService();
      final provider = ScanProvider(urlSafetyService: safety);
      const link = 'https://a.example/';

      provider.setScanResult(link, CodeContentType.url);
      final check = provider.checkUrlSafety(link);
      await Future<void>.delayed(Duration.zero);
      safety.pending[link]!.complete([
        _result(passed: true),
        const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameRedirect),
          passed: false,
          message: AppMessage(AppMessageKey.redirectUnavailable),
        ),
      ]);

      expect(await check, 100);
      expect(provider.hasNetworkError, isTrue);
      provider.dispose();
    });

    test('the re-check button also covers VirusTotal errors', () async {
      final safety = _ControlledSafetyService();
      final provider = ScanProvider(urlSafetyService: safety);
      const link = 'https://a.example/';

      provider.setScanResult(link, CodeContentType.url);
      final check = provider.checkUrlSafety(link);
      await Future<void>.delayed(Duration.zero);
      safety.pending[link]!.complete([
        _result(passed: true),
        const SafetyCheckResult(
          checkName: AppMessage(AppMessageKey.checkNameVirusTotal),
          passed: false,
          message: AppMessage(AppMessageKey.virusTotalUnavailable),
        ),
      ]);
      await check;

      expect(provider.hasNetworkError, isTrue);
      provider.dispose();
    });

    test('returns null when a newer scan took over', () async {
      final safety = _ControlledSafetyService();
      final provider = ScanProvider(urlSafetyService: safety);
      const link = 'https://a.example/';

      provider.setScanResult(link, CodeContentType.url);
      final check = provider.checkUrlSafety(link);
      await Future<void>.delayed(Duration.zero);
      provider.clearScan();
      safety.pending[link]!.complete([_result(passed: false)]);

      expect(await check, isNull);
      provider.dispose();
    });

    test('returns 0 when the checks fail with an error', () async {
      final safety = _ControlledSafetyService();
      final provider = ScanProvider(urlSafetyService: safety);
      const link = 'https://a.example/';

      provider.setScanResult(link, CodeContentType.url);
      final check = provider.checkUrlSafety(link);
      await Future<void>.delayed(Duration.zero);
      safety.pending[link]!.completeError(Exception('offline'));

      expect(await check, 0);
      expect(provider.isSafeUrl, isFalse);
      provider.dispose();
    });

    test('returns null for text that is not a link', () async {
      final provider = ScanProvider(
        urlSafetyService: _ControlledSafetyService(),
      );
      provider.setScanResult('Hello', CodeContentType.text);

      expect(await provider.checkUrlSafety('Hello'), isNull);
      expect(provider.currentSafetyScore, 100);
      provider.dispose();
    });
  });

  group('ScanProvider link detection', () {
    late ScanProvider provider;

    setUp(() => provider = ScanProvider());
    tearDown(() => provider.dispose());

    test('a link with a non-ASCII host is a URL, so it gets checked', () {
      provider.setScanResult('https://аpple.com/', CodeContentType.url);
      expect(provider.isUrl, isTrue);
      expect(provider.isBrokenLink, isFalse);
    });

    test('the user@host trick is a URL, so it gets checked', () {
      provider.setScanResult('https://bank@evil.example/', CodeContentType.url);
      expect(provider.isUrl, isTrue);
    });

    test('a malformed link is flagged as broken', () {
      provider.setScanResult('http://[bad-host/path', CodeContentType.url);
      expect(provider.isUrl, isFalse);
      expect(provider.isBrokenLink, isTrue);
    });

    test('plain text is neither a link nor a broken link', () {
      provider.setScanResult('Hello there', CodeContentType.text);
      expect(provider.isUrl, isFalse);
      expect(provider.isBrokenLink, isFalse);
    });

    test('clearScan resets the broken-link flag', () {
      provider.setScanResult('http://[bad', CodeContentType.url);
      provider.clearScan();
      expect(provider.isBrokenLink, isFalse);
    });
  });
}

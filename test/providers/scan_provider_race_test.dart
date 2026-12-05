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

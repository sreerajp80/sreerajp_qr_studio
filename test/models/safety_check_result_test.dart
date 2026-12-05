import 'package:flutter_test/flutter_test.dart';
import 'package:sreerajp_qr_studio/models/app_message.dart';
import 'package:sreerajp_qr_studio/models/safety_check_result.dart';

SafetyCheckResult _result(AppMessageKey key, {bool passed = false}) =>
    SafetyCheckResult(
      checkName: const AppMessage(AppMessageKey.checkNamePattern),
      passed: passed,
      message: AppMessage(key),
    );

void main() {
  group('SafetyCheckResult.isInconclusive', () {
    test('network and service errors are inconclusive', () {
      for (final key in [
        AppMessageKey.sslUnverifiable,
        AppMessageKey.redirectUnavailable,
        AppMessageKey.homographUnavailable,
        AppMessageKey.maliciousRateLimited,
        AppMessageKey.virusTotalUnavailable,
        AppMessageKey.virusTotalApiError,
        AppMessageKey.virusTotalRateLimited,
        AppMessageKey.urlhausUnavailable,
        AppMessageKey.urlhausApiError,
        AppMessageKey.phishTankUnavailable,
        AppMessageKey.phishTankApiError,
        AppMessageKey.openPhishUnavailable,
      ]) {
        expect(_result(key).isInconclusive, isTrue, reason: key.name);
      }
    });

    test('a rejected certificate is a real failure, not inconclusive', () {
      for (final key in [
        AppMessageKey.sslExpired,
        AppMessageKey.sslNotYetValid,
        AppMessageKey.sslUntrusted,
      ]) {
        expect(_result(key).isInconclusive, isFalse, reason: key.name);
      }
    });

    test('real findings and passes are not inconclusive', () {
      expect(_result(AppMessageKey.patternDetected).isInconclusive, isFalse);
      expect(
        _result(AppMessageKey.homographPunycodeInvalid).isInconclusive,
        isFalse,
      );
      expect(
        _result(AppMessageKey.sslValid, passed: true).isInconclusive,
        isFalse,
      );
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:sreerajp_qr_studio/models/safety_level.dart';

void main() {
  group('SafetyLevel.fromScore', () {
    test('80 to 100 is safe', () {
      expect(SafetyLevel.fromScore(100), SafetyLevel.safe);
      expect(SafetyLevel.fromScore(80), SafetyLevel.safe);
    });

    test('60 to 79 is caution', () {
      expect(SafetyLevel.fromScore(79), SafetyLevel.caution);
      expect(SafetyLevel.fromScore(60), SafetyLevel.caution);
    });

    test('0 to 59 is danger', () {
      expect(SafetyLevel.fromScore(59), SafetyLevel.danger);
      expect(SafetyLevel.fromScore(0), SafetyLevel.danger);
    });
  });
}

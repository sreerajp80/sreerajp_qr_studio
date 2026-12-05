import 'package:flutter_test/flutter_test.dart';
import 'package:sreerajp_qr_studio/models/scan_record.dart';
import 'package:sreerajp_qr_studio/services/history_display_service.dart';

ScanRecord _record(
  String raw, {
  String category = 'text',
  Map<String, dynamic>? metadata,
}) => ScanRecord(
  id: '1',
  timestamp: DateTime(2026, 12, 5),
  rawContent: raw,
  barcodeFormat: 'qrCode',
  category: category,
  metadata: metadata,
);

String? _title(String raw, {Map<String, dynamic>? metadata}) =>
    HistoryDisplayService.titleFor(_record(raw, metadata: metadata));

void main() {
  group('HistoryDisplayService links', () {
    test('drops https:// and a bare trailing slash', () {
      expect(_title('https://example.com/'), 'example.com');
    });

    test('keeps the path and query', () {
      expect(_title('https://example.com/docs?id=7'), 'example.com/docs?id=7');
    });

    test('keeps a punycode host in its ASCII form', () {
      expect(
        _title('https://xn--pple-43d.com/login'),
        'xn--pple-43d.com/login',
      );
    });

    test('drops the user@ part, so the real host shows', () {
      expect(_title('https://bank@evil.example/'), 'evil.example');
    });

    test('a Unicode host falls back to the raw text', () {
      expect(_title('https://аpple.com/'), isNull);
    });
  });

  group('HistoryDisplayService payloads', () {
    test('calendar event shows its summary', () {
      expect(
        _title('BEGIN:VEVENT\nSUMMARY:Test Meeting\nEND:VEVENT'),
        'Test Meeting',
      );
    });

    test('Wi-Fi shows the network name and never the password', () {
      final title = _title('WIFI:S:HomeNet;T:WPA;P:secret123;;');
      expect(title, 'HomeNet');
      expect(title, isNot(contains('secret123')));
    });

    test('2FA shows issuer and account and never the secret', () {
      final title = _title(
        'otpauth://totp/Example:alice@example.com?secret=JBSWY3DPEHPK3PXP&issuer=Example',
      );
      expect(title, isNotNull);
      expect(title, contains('Example'));
      expect(title, isNot(contains('JBSWY3DPEHPK3PXP')));
    });

    test('contact shows the name', () {
      expect(_title('MECARD:N:Doe,John;TEL:12345678;;'), contains('John'));
    });

    test('phone shows the number', () {
      expect(_title('tel:+911234567890'), '+911234567890');
    });

    test('plain text has no better title', () {
      expect(_title('Plain note text'), isNull);
    });

    test('an encrypted record is never parsed for the list', () {
      expect(
        _title('WIFI:S:HomeNet;T:WPA;P:x;;', metadata: const {'isStego': true}),
        isNull,
      );
    });

    test('empty and odd input never throws', () {
      expect(_title(''), isNull);
      expect(_title('   '), isNull);
      expect(_title('https://'), isNull);
      expect(_title('BEGIN:VEVENT'), isNull);
    });
  });
}

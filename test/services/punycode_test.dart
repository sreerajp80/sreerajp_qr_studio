import 'package:flutter_test/flutter_test.dart';
import 'package:sreerajp_qr_studio/services/punycode.dart';

void main() {
  group('Punycode.decodeLabel', () {
    test('decodes well-known samples', () {
      expect(Punycode.decodeLabel('bcher-kva'), 'bücher');
      expect(Punycode.decodeLabel('mnchen-3ya'), 'münchen');
    });

    test('decodes the Cyrillic "apple" lookalike', () {
      // xn--pple-43d.com is аpple.com with a Cyrillic а (U+0430).
      expect(Punycode.decodeLabel('pple-43d'), 'аpple');
    });

    test('decodes RFC 3492 sample (Arabic)', () {
      expect(
        Punycode.decodeLabel('egbpdaj6bu4bxfgehfvwxn'),
        'ليهمابتكلموشعربي؟',
      );
    });

    test('returns null for text that is not punycode', () {
      expect(Punycode.decodeLabel(r'ab$'), isNull);
      expect(Punycode.decodeLabel('é-abc'), isNull);
      expect(Punycode.decodeLabel('99999999999999'), isNull);
    });
  });

  group('Punycode.decodeHost', () {
    test('decodes only xn-- labels and keeps the rest', () {
      expect(Punycode.decodeHost('xn--pple-43d.com'), 'аpple.com');
      expect(Punycode.decodeHost('www.example.com'), 'www.example.com');
      expect(Punycode.decodeHost('XN--BCHER-KVA.de'), 'bücher.de');
    });

    test('returns null when one label is broken', () {
      expect(Punycode.decodeHost(r'xn--ab$.com'), isNull);
    });

    test('hasEncodedLabel finds xn-- in any label', () {
      expect(Punycode.hasEncodedLabel('shop.xn--pple-43d.com'), isTrue);
      expect(Punycode.hasEncodedLabel('example.com'), isFalse);
    });
  });
}

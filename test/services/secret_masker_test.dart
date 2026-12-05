import 'package:flutter_test/flutter_test.dart';
import 'package:sreerajp_qr_studio/services/secret_masker.dart';

void main() {
  const mask = SecretMasker.mask;

  group('SecretMasker.maskForDisplay', () {
    test('hides the Wi-Fi password and keeps the rest', () {
      expect(
        SecretMasker.maskForDisplay('WIFI:T:WPA;S:TestNet;P:secret123;;'),
        'WIFI:T:WPA;S:TestNet;P:$mask;;',
      );
    });

    test('hides a Wi-Fi password with an escaped semicolon', () {
      expect(
        SecretMasker.maskForDisplay(r'WIFI:S:Home;P:pa\;ss;T:WPA;;'),
        'WIFI:S:Home;P:$mask;T:WPA;;',
      );
    });

    test('hides the password when it is the first field', () {
      expect(
        SecretMasker.maskForDisplay('WIFI:P:topsecret;S:Home;T:WPA;;'),
        'WIFI:P:$mask;S:Home;T:WPA;;',
      );
    });

    test('does not touch a network name that starts with P', () {
      expect(
        SecretMasker.maskForDisplay('WIFI:S:Park;T:nopass;;'),
        'WIFI:S:Park;T:nopass;;',
      );
    });

    test('leaves an open Wi-Fi network (empty password) as it is', () {
      expect(
        SecretMasker.maskForDisplay('WIFI:T:nopass;S:Cafe;P:;;'),
        'WIFI:T:nopass;S:Cafe;P:;;',
      );
    });

    test('hides the 2FA seed in an otpauth link', () {
      expect(
        SecretMasker.maskForDisplay(
          'otpauth://totp/Bank:me?secret=JBSWY3DPEHPK3PXP&issuer=Bank',
        ),
        'otpauth://totp/Bank:me?secret=$mask&issuer=Bank',
      );
    });

    test('hides the data of an authenticator export link', () {
      expect(
        SecretMasker.maskForDisplay('otpauth-migration://offline?data=CjEKCk'),
        'otpauth-migration://offline?data=$mask',
      );
    });

    test('leaves other text unchanged', () {
      const url = 'https://example.com/?secret=not-a-2fa-seed';
      expect(SecretMasker.maskForDisplay(url), url);
      expect(SecretMasker.maskForDisplay('Hello'), 'Hello');
    });
  });
}

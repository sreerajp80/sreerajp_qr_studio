/// Hides secrets inside raw scanned text before it is shown on screen.
///
/// The Wi-Fi card already hides its password behind a "show" button, so the
/// raw text next to it must not show the same password in the clear. Copy,
/// share and export keep using the real text; this is for display only.
class SecretMasker {
  const SecretMasker._();

  /// Fixed mask, so the length of the secret is not shown either.
  static const String mask = '••••••••';

  // `P:` field of a `WIFI:` code, first or after a `;`. `\;` is an escaped
  // `;` inside the value.
  static final RegExp _wifiPassword = RegExp(
    r'(^\s*WIFI:|;)(P:)((?:\\.|[^;\\])*)',
    caseSensitive: false,
  );

  // `secret=` of an `otpauth://` link (2FA seed).
  static final RegExp _otpSecret = RegExp(
    r'([?&]secret=)([^&#]*)',
    caseSensitive: false,
  );

  // `data=` of an `otpauth-migration://` link (a whole authenticator export).
  static final RegExp _migrationData = RegExp(
    r'([?&]data=)([^&#]*)',
    caseSensitive: false,
  );

  /// Returns [raw] with Wi-Fi passwords and 2FA seeds replaced by [mask].
  /// Any other text comes back unchanged.
  static String maskForDisplay(String raw) {
    final lower = raw.trimLeft().toLowerCase();
    if (lower.startsWith('wifi:')) {
      return raw.replaceAllMapped(_wifiPassword, (m) {
        final value = m.group(3) ?? '';
        return value.isEmpty ? m.group(0)! : '${m.group(1)}${m.group(2)}$mask';
      });
    }
    if (lower.startsWith('otpauth-migration:')) {
      return raw.replaceAllMapped(_migrationData, (m) => '${m.group(1)}$mask');
    }
    if (lower.startsWith('otpauth:')) {
      return raw.replaceAllMapped(_otpSecret, (m) => '${m.group(1)}$mask');
    }
    return raw;
  }
}

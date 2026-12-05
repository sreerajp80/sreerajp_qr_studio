/// Decodes internationalized domain names written in punycode (RFC 3492).
///
/// A web address such as `xn--pple-43d.com` is how `аpple.com` (with a
/// Cyrillic `а`) travels on the wire. Lookalike checks must run on the decoded
/// text, or the trick passes as plain ASCII.
class Punycode {
  const Punycode._();

  static const String acePrefix = 'xn--';

  static const int _base = 36;
  static const int _tMin = 1;
  static const int _tMax = 26;
  static const int _skew = 38;
  static const int _damp = 700;
  static const int _initialBias = 72;
  static const int _initialN = 128;
  static const int _maxCodePoint = 0x10FFFF;

  /// Whether any dot-separated label of [host] starts with `xn--`.
  static bool hasEncodedLabel(String host) =>
      host.toLowerCase().split('.').any((label) => label.startsWith(acePrefix));

  /// Decodes every `xn--` label of [host] and keeps the other labels as they
  /// are. Returns `null` when a label is not valid punycode.
  static String? decodeHost(String host) {
    final labels = host.split('.');
    final out = <String>[];
    for (final label in labels) {
      if (label.toLowerCase().startsWith(acePrefix)) {
        final decoded = decodeLabel(label.substring(acePrefix.length));
        if (decoded == null) return null;
        out.add(decoded);
      } else {
        out.add(label);
      }
    }
    return out.join('.');
  }

  /// Decodes one punycode label (without the `xn--` prefix). Returns `null`
  /// when the input is not valid punycode.
  static String? decodeLabel(String input) {
    final lower = input.toLowerCase();
    final output = <int>[];

    // Basic (ASCII) code points come before the last '-'.
    final lastDash = lower.lastIndexOf('-');
    if (lastDash > 0) {
      for (final unit in lower.substring(0, lastDash).codeUnits) {
        if (unit >= 0x80) return null;
        output.add(unit);
      }
    }

    var n = _initialN;
    var i = 0;
    var bias = _initialBias;
    var pos = lastDash > 0 ? lastDash + 1 : 0;

    while (pos < lower.length) {
      final oldI = i;
      var w = 1;
      for (var k = _base; ; k += _base) {
        if (pos >= lower.length) return null;
        final digit = _digitValue(lower.codeUnitAt(pos++));
        if (digit < 0) return null;
        i += digit * w;
        if (i > _maxCodePoint * 64) return null;
        final t = k <= bias ? _tMin : (k >= bias + _tMax ? _tMax : k - bias);
        if (digit < t) break;
        w *= _base - t;
        if (w > _maxCodePoint * 64) return null;
      }
      final length = output.length + 1;
      bias = _adapt(i - oldI, length, oldI == 0);
      n += i ~/ length;
      i %= length;
      if (n > _maxCodePoint || (n >= 0xD800 && n <= 0xDFFF)) return null;
      output.insert(i, n);
      i++;
    }
    return String.fromCharCodes(output);
  }

  static int _digitValue(int unit) {
    if (unit >= 0x61 && unit <= 0x7A) return unit - 0x61; // a-z
    if (unit >= 0x30 && unit <= 0x39) return unit - 0x30 + 26; // 0-9
    return -1;
  }

  static int _adapt(int delta, int numPoints, bool firstTime) {
    var d = firstTime ? delta ~/ _damp : delta ~/ 2;
    d += d ~/ numPoints;
    var k = 0;
    while (d > ((_base - _tMin) * _tMax) ~/ 2) {
      d ~/= _base - _tMin;
      k += _base;
    }
    return k + ((_base - _tMin + 1) * d) ~/ (d + _skew);
  }
}

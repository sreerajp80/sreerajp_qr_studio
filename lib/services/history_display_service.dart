import 'package:sreerajp_qr_studio/models/parsed_payload.dart';
import 'package:sreerajp_qr_studio/models/scan_record.dart';
import 'package:sreerajp_qr_studio/services/payload_parser_service.dart';

/// Picks a short, readable title for a scan history row, such as the event
/// name of a calendar code or the network name of a Wi-Fi code.
///
/// Holds no UI text: the title is always taken from the scanned data. It never
/// returns a Wi-Fi password or a 2FA secret, and it never decodes a punycode
/// web address to Unicode, because a decoded lookalike (`аpple.com`) reads as
/// the real site.
class HistoryDisplayService {
  const HistoryDisplayService._();

  static final PayloadParserService _parser = PayloadParserService();

  static final RegExp _webLink = RegExp(r'^https?://', caseSensitive: false);
  static final RegExp _ascii = RegExp(r'^[\x21-\x7E]+$');

  /// Returns the title for [record], or `null` when there is no better title
  /// than the raw text. The caller then shows the masked raw text instead.
  static String? titleFor(ScanRecord record) {
    try {
      if (record.metadata?['isStego'] == true) return null;
      final raw = record.rawContent.trim();
      if (raw.isEmpty) return null;
      if (_webLink.hasMatch(raw)) return _linkTitle(raw);
      return _payloadTitle(_parser.parse(raw));
    } catch (_) {
      // A bad record must never break the list.
      return null;
    }
  }

  /// Host and path of a web link, without `https://` or any `user@` part.
  /// Returns `null` for a host that is not plain ASCII, so a Unicode lookalike
  /// is shown as scanned, with its `https://`.
  static String? _linkTitle(String raw) {
    final hostStart = raw.indexOf('://') + 3;
    final rest = raw.substring(hostStart);
    final hostEnd = rest.indexOf(RegExp(r'[/?#]'));
    final authority = hostEnd == -1 ? rest : rest.substring(0, hostEnd);
    if (authority.isEmpty || !_ascii.hasMatch(authority)) return null;

    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) return null;

    final buffer = StringBuffer(uri.host);
    if (uri.hasPort) buffer.write(':${uri.port}');
    if (uri.path.isNotEmpty && uri.path != '/') buffer.write(uri.path);
    if (uri.hasQuery) buffer.write('?${uri.query}');
    return buffer.toString();
  }

  static String? _payloadTitle(ParsedPayload payload) {
    final String title;
    switch (payload) {
      case WifiPayload(:final ssid):
        title = ssid;
      case ContactPayload(:final name, :final organization):
        title = name.trim().isNotEmpty ? name : organization;
      case CalendarPayload(:final summary):
        title = summary;
      case GeoPayload(
        :final label,
        :final query,
        :final latitude,
        :final longitude,
      ):
        if (label.trim().isNotEmpty) {
          title = label;
        } else if (query.trim().isNotEmpty) {
          title = query;
        } else {
          title =
              '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
        }
      case PaymentPayload(:final payeeName, :final payeeAddress):
        title = payeeName.trim().isNotEmpty ? payeeName : payeeAddress;
      case TotpPayload(:final issuer, :final accountName):
        final parts = [
          issuer.trim(),
          accountName.trim(),
        ].where((p) => p.isNotEmpty).toSet();
        title = parts.join(' · ');
      case EmailPayload(:final toAddress):
        title = toAddress;
      case PhonePayload(:final number):
        title = number;
      case SmsPayload(:final number):
        title = number;
      default:
        return null;
    }
    final trimmed = title.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

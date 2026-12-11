import 'package:sreerajp_qr_studio/l10n/gen/app_localizations.dart';
import 'package:sreerajp_qr_studio/models/code_content_type.dart';
import 'package:sreerajp_qr_studio/models/parsed_payload.dart';

/// Localized name of what a scanned code carries (Link, Wi-Fi, Text, …).
///
/// Use this instead of the enum's `name`, which is English code text.
String contentTypeLabel(AppLocalizations l10n, CodeContentType type) {
  switch (type) {
    case CodeContentType.url:
      return l10n.labelHistoryTypeUrl;
    case CodeContentType.wifi:
      return l10n.labelHistoryTypeWifi;
    case CodeContentType.contactInfo:
      return l10n.labelHistoryTypeContact;
    case CodeContentType.geo:
      return l10n.labelHistoryTypeGeo;
    case CodeContentType.calendarEvent:
      return l10n.labelHistoryTypeCalendar;
    case CodeContentType.email:
      return l10n.labelHistoryTypeEmail;
    case CodeContentType.phone:
      return l10n.labelHistoryTypePhone;
    case CodeContentType.sms:
      return l10n.labelHistoryTypeSms;
    case CodeContentType.product:
      return l10n.labelHistoryTypeProduct;
    case CodeContentType.isbn:
      return l10n.labelHistoryTypeIsbn;
    case CodeContentType.driverLicense:
      return l10n.labelHistoryTypeIdCard;
    case CodeContentType.text:
    case CodeContentType.unknown:
      return l10n.labelHistoryTypeText;
  }
}

/// Localized name of a parsed payload's type (Wi-Fi, Payment, 2FA code, …).
String payloadTypeLabel(AppLocalizations l10n, PayloadType type) {
  switch (type) {
    case PayloadType.wifi:
      return l10n.labelHistoryTypeWifi;
    case PayloadType.contact:
      return l10n.labelHistoryTypeContact;
    case PayloadType.geo:
      return l10n.labelHistoryTypeGeo;
    case PayloadType.calendar:
      return l10n.labelHistoryTypeCalendar;
    case PayloadType.payment:
      return l10n.labelHistoryTypePayment;
    case PayloadType.totp:
      return l10n.labelHistoryTypeTotp;
    case PayloadType.email:
      return l10n.labelHistoryTypeEmail;
    case PayloadType.phone:
      return l10n.labelHistoryTypePhone;
    case PayloadType.sms:
      return l10n.labelHistoryTypeSms;
    case PayloadType.appLink:
      return l10n.labelHistoryTypeAppLink;
    case PayloadType.productBarcode:
      return l10n.labelHistoryTypeProduct;
    case PayloadType.isbn:
      return l10n.labelHistoryTypeIsbn;
    case PayloadType.idCard:
      return l10n.labelHistoryTypeIdCard;
    case PayloadType.generic:
      return l10n.labelHistoryTypeText;
  }
}

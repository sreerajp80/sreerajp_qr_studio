import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sreerajp_qr_studio/models/parsed_payload.dart';
import 'package:sreerajp_qr_studio/models/wifi_connect_result.dart';

/// Helper service for performing native 1-tap actions on parsed QR payloads.
class PayloadActionService {
  /// Opens system Wi-Fi settings or Wi-Fi configuration screen.
  static Future<bool> openWifiSettings() async {
    try {
      final intentUri = Uri.parse(
        'intent:#Intent;action=android.settings.WIFI_SETTINGS;end',
      );
      if (await canLaunchUrl(intentUri)) {
        return await launchUrl(intentUri, mode: LaunchMode.externalApplication);
      }
      // Fallback to settings URI
      final settingsUri = Uri.parse('android.settings.WIFI_SETTINGS');
      if (await canLaunchUrl(settingsUri)) {
        return await launchUrl(
          settingsUri,
          mode: LaunchMode.externalApplication,
        );
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Opens Google Maps with coordinates, or any map app through `geo:`.
  static Future<bool> openGoogleMaps(GeoPayload geo) async {
    try {
      final mapsUrl = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${geo.latitude},${geo.longitude}',
      );
      if (await canLaunchUrl(mapsUrl)) {
        return await launchUrl(mapsUrl, mode: LaunchMode.externalApplication);
      }
      final geoUri = Uri.parse('geo:${geo.latitude},${geo.longitude}');
      if (await canLaunchUrl(geoUri)) {
        return await launchUrl(geoUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      // No app can open it; the caller shows a friendly message.
    }
    return false;
  }

  static const MethodChannel _actionsChannel = MethodChannel(
    'in.sreerajp.qr_studio/actions',
  );

  /// Opens Android's "new contact" screen with the scanned details filled
  /// in. The user saves it there. Works offline.
  static Future<bool> saveContact(ContactPayload contact) async {
    try {
      final ok = await _actionsChannel.invokeMethod<bool>('saveContact', {
        'name': contact.name,
        'phones': contact.phones.map((p) => p.value).take(3).toList(),
        'emails': contact.emails.map((e) => e.value).take(3).toList(),
        'company': contact.organization,
        'jobTitle': contact.title,
        'address': contact.addresses.isEmpty ? '' : contact.addresses.first,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  /// Opens the phone's own calendar app with the event filled in. The user
  /// saves it there. Works offline; nothing is sent to a website.
  static Future<bool> addToCalendar(CalendarPayload calendar) async {
    try {
      final begin = calendar.dtStart ?? DateTime.now();
      final end = calendar.dtEnd ?? begin.add(const Duration(hours: 1));
      final ok = await _actionsChannel.invokeMethod<bool>('addCalendarEvent', {
        'title': calendar.summary,
        'description': calendar.description,
        'location': calendar.location,
        'beginMillis': begin.millisecondsSinceEpoch,
        'endMillis': end.millisecondsSinceEpoch,
        'allDay': calendar.isAllDay,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static final RegExp _upiAmountPattern = RegExp(r'^\d{1,7}(\.\d{1,2})?$');
  static final RegExp _upiAmParam = RegExp(
    r'([?&])am=[^&#]*',
    caseSensitive: false,
  );

  /// True when a UPI payload carries no usable amount (missing, empty,
  /// unparseable, or zero/negative). Some UPI apps reject such links when they
  /// are opened from another app, so the user must supply the amount first.
  static bool upiNeedsAmount(PaymentPayload payment) {
    if (payment.scheme != PaymentScheme.upi) return false;
    final value = double.tryParse(payment.amount.trim());
    return value == null || value <= 0;
  }

  /// True when [text] is a valid UPI amount: digits with up to 2 decimal
  /// places and a value of at least 1. The UPI app applies its own upper limit.
  static bool isValidUpiAmount(String text) {
    final trimmed = text.trim();
    if (!_upiAmountPattern.hasMatch(trimmed)) return false;
    final value = double.tryParse(trimmed);
    return value != null && value >= 1;
  }

  /// Returns [raw] with its `am` parameter set to [amount] (formatted to 2
  /// decimal places). An existing `am` value is replaced; otherwise `am` is
  /// appended. The rest of the link is kept byte-for-byte as scanned.
  /// If [amount] is not a number, [raw] is returned unchanged.
  static String withUpiAmount(String raw, String amount) {
    final value = double.tryParse(amount.trim());
    if (value == null || !value.isFinite) return raw;
    final formatted = value.toStringAsFixed(2);
    if (_upiAmParam.hasMatch(raw)) {
      return raw.replaceFirstMapped(
        _upiAmParam,
        (m) => '${m.group(1)}am=$formatted',
      );
    }
    final separator = raw.contains('?') ? '&' : '?';
    return '$raw${separator}am=$formatted';
  }

  /// Launches payment app deep link (UPI, Crypto, SEPA).
  ///
  /// For UPI, a user-entered [amount] is written into the link's `am` value.
  static Future<bool> payViaApp(
    PaymentPayload payment, {
    String? amount,
  }) async {
    final link = amount != null && payment.scheme == PaymentScheme.upi
        ? withUpiAmount(payment.rawContent, amount)
        : payment.rawContent;
    final uri = Uri.tryParse(link);
    if (uri == null) return false;
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      // Fallback direct launch attempt for custom deep link schemes
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Imports TOTP payload into an authenticator app (Google Authenticator, Authy, etc.).
  static Future<bool> importToAuthenticator(TotpPayload totp) async {
    final uri = Uri.tryParse(totp.rawContent);
    if (uri == null) return false;
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Opens the default email app to compose an email.
  static Future<bool> sendEmail(EmailPayload email) async {
    final uri = Uri(
      scheme: 'mailto',
      path: email.toAddress,
      queryParameters: <String, String>{
        if (email.subject.isNotEmpty) 'subject': email.subject,
        if (email.body.isNotEmpty) 'body': email.body,
        if (email.cc.isNotEmpty) 'cc': email.cc,
        if (email.bcc.isNotEmpty) 'bcc': email.bcc,
      },
    );
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Opens the phone dialer with the given number.
  static Future<bool> dialPhone(PhonePayload phone) async {
    try {
      final uri = Uri(scheme: 'tel', path: phone.number);
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Opens the messaging app with the given number and optional body.
  static Future<bool> sendSms(SmsPayload sms) async {
    final uri = Uri(
      scheme: 'sms',
      path: sms.number,
      queryParameters: <String, String>{
        if (sms.body.isNotEmpty) 'body': sms.body,
      },
    );
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Opens an app deep link in its native app.
  static Future<bool> openAppLink(AppLinkPayload appLink) async {
    final uri = Uri.tryParse(appLink.deepLinkUri);
    if (uri == null) return false;
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Opens a product search for the given barcode on Open Food Facts and Google.
  static Future<bool> searchProduct(
    ProductBarcodePayload product, {
    bool useOpenFoodFacts = true,
  }) async {
    final String searchUrl;
    if (useOpenFoodFacts) {
      searchUrl = 'https://world.openfoodfacts.org/product/${product.code}';
    } else {
      searchUrl =
          'https://www.google.com/search?q=${Uri.encodeComponent(product.code)}+barcode';
    }
    final uri = Uri.parse(searchUrl);
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Opens a book lookup for the given ISBN on Google Books or Open Library.
  static Future<bool> lookupBook(
    IsbnPayload isbn, {
    bool useGoogleBooks = true,
  }) async {
    final String lookupUrl;
    if (useGoogleBooks) {
      lookupUrl = 'https://books.google.com/books?vid=ISBN${isbn.isbn}';
    } else {
      lookupUrl = 'https://openlibrary.org/isbn/${isbn.isbn}';
    }
    final uri = Uri.parse(lookupUrl);
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  static const MethodChannel _wifiChannel = MethodChannel(
    'in.sreerajp.qr_studio/wifi',
  );

  /// Adds a Wi-Fi network through Android's own "Add networks" screen (or the
  /// older suggestion / configuration APIs) and reports what really happened.
  ///
  /// If Android cannot add the network, Wi-Fi Settings is opened instead.
  static Future<WifiConnectResult> connectToWifi(WifiPayload wifi) async {
    try {
      final status = await _wifiChannel.invokeMethod<String>('connectWifi', {
        'ssid': wifi.ssid,
        'password': wifi.password,
        'securityType': wifi.securityType,
        'isHidden': wifi.isHidden,
      });
      switch (status) {
        case 'saved':
          return WifiConnectResult.saved;
        case 'suggested':
          return WifiConnectResult.suggested;
        case 'cancelled':
          return WifiConnectResult.cancelled;
      }
      // 'failed', 'unsupported' or an unknown value: fall through.
    } catch (_) {
      // Channel not available or failed on the platform: fall through.
    }
    return await openWifiSettings()
        ? WifiConnectResult.openedSettings
        : WifiConnectResult.failed;
  }
}

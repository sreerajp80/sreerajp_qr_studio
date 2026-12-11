import 'package:flutter/foundation.dart';
import 'package:sreerajp_qr_studio/models/app_message.dart';

/// The kind of encrypted container detected in the QR or barcode payload.
enum EncryptedContainerType {
  /// AirQR optical transfer frame (`textdataqr://`)
  airQr,

  /// Dual-layer StegoQR payload (`STEGOQR:v1:` or `--STEGOQR--`)
  stegoQr,

  /// Standard JSON Crypto container (`{"iv":..., "ciphertext":...}`)
  jsonEnvelope,

  /// PGP / ASCII-armored block (`-----BEGIN PGP MESSAGE-----`)
  pgp,

  /// Custom or raw ciphertext
  custom,
}

/// Immutable data model holding parsed encrypted container properties and decrypted payload state.
@immutable
class EncryptedPayloadData {
  final EncryptedContainerType containerType;
  final String rawContent;
  final String publicDisplay;
  final String? fileName;
  final String? mimeType;
  final String? salt;
  final String? iv;
  final String? ciphertext;
  final String? digest;
  final bool isGzipped;
  final int totalFrames;
  final int frameIndex;
  final bool isUnlocked;
  final String? decryptedPayload;

  /// True when the payload was unlocked through an old, weak scheme
  /// (unsalted SHA-256 key, or AES-CBC with no tamper check). Read-only
  /// compatibility; the app never writes these formats.
  final bool isLegacyFormat;
  final AppMessage? error;

  const EncryptedPayloadData({
    required this.containerType,
    required this.rawContent,
    required this.publicDisplay,
    this.fileName,
    this.mimeType,
    this.salt,
    this.iv,
    this.ciphertext,
    this.digest,
    this.isGzipped = false,
    this.totalFrames = 1,
    this.frameIndex = 0,
    this.isUnlocked = false,
    this.decryptedPayload,
    this.isLegacyFormat = false,
    this.error,
  });

  EncryptedPayloadData copyWith({
    EncryptedContainerType? containerType,
    String? rawContent,
    String? publicDisplay,
    String? fileName,
    String? mimeType,
    String? salt,
    String? iv,
    String? ciphertext,
    String? digest,
    bool? isGzipped,
    int? totalFrames,
    int? frameIndex,
    bool? isUnlocked,
    String? decryptedPayload,
    bool? isLegacyFormat,
    AppMessage? error,

    /// Drops the old error, for example after a successful unlock.
    bool clearError = false,
  }) {
    return EncryptedPayloadData(
      containerType: containerType ?? this.containerType,
      rawContent: rawContent ?? this.rawContent,
      publicDisplay: publicDisplay ?? this.publicDisplay,
      fileName: fileName ?? this.fileName,
      mimeType: mimeType ?? this.mimeType,
      salt: salt ?? this.salt,
      iv: iv ?? this.iv,
      ciphertext: ciphertext ?? this.ciphertext,
      digest: digest ?? this.digest,
      isGzipped: isGzipped ?? this.isGzipped,
      totalFrames: totalFrames ?? this.totalFrames,
      frameIndex: frameIndex ?? this.frameIndex,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      decryptedPayload: decryptedPayload ?? this.decryptedPayload,
      isLegacyFormat: isLegacyFormat ?? this.isLegacyFormat,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

import 'package:sreerajp_qr_studio/models/parsed_payload.dart';
import 'package:sreerajp_qr_studio/models/safety_check_result.dart';
import 'package:sreerajp_qr_studio/models/scan_record.dart';
import 'package:sreerajp_qr_studio/models/code_content_type.dart';
import 'package:sreerajp_qr_studio/models/code_format.dart';

/// Domain model representing an individual scanned item in a continuous batch.
class BatchScanItem {
  final String id;
  final DateTime timestamp;
  final String rawValue;
  final CodeContentType format;

  /// The symbology (QR Code, EAN-13, ...), saved to history as the format.
  final CodeFormat codeFormat;
  final ParsedPayload? parsedPayload;
  final bool isUrl;
  final bool? isSafeUrl;
  final int safetyScore;
  final List<SafetyCheckResult> safetyChecks;
  final bool isAnalyzing;

  const BatchScanItem({
    required this.id,
    required this.timestamp,
    required this.rawValue,
    required this.format,
    this.codeFormat = CodeFormat.unknown,
    this.parsedPayload,
    this.isUrl = false,
    this.isSafeUrl,
    this.safetyScore = 100,
    this.safetyChecks = const [],
    this.isAnalyzing = false,
  });

  BatchScanItem copyWith({
    String? id,
    DateTime? timestamp,
    String? rawValue,
    CodeContentType? format,
    CodeFormat? codeFormat,
    ParsedPayload? parsedPayload,
    bool? isUrl,
    bool? isSafeUrl,
    int? safetyScore,
    List<SafetyCheckResult>? safetyChecks,
    bool? isAnalyzing,
  }) {
    return BatchScanItem(
      id: id ?? this.id,
      timestamp: timestamp ?? this.timestamp,
      rawValue: rawValue ?? this.rawValue,
      format: format ?? this.format,
      codeFormat: codeFormat ?? this.codeFormat,
      parsedPayload: parsedPayload ?? this.parsedPayload,
      isUrl: isUrl ?? this.isUrl,
      isSafeUrl: isSafeUrl ?? this.isSafeUrl,
      safetyScore: safetyScore ?? this.safetyScore,
      safetyChecks: safetyChecks ?? this.safetyChecks,
      isAnalyzing: isAnalyzing ?? this.isAnalyzing,
    );
  }

  /// Converts this batch item into a persistent [ScanRecord].
  ScanRecord toScanRecord({String? notes, String? locationTag}) {
    String category = 'text';
    if (parsedPayload != null && parsedPayload!.type != PayloadType.generic) {
      category = parsedPayload!.type.name;
    } else if (isUrl) {
      category = 'url';
    } else if (format != CodeContentType.unknown) {
      category = 'barcode';
    }

    return ScanRecord(
      id: id,
      timestamp: timestamp,
      rawContent: rawValue,
      barcodeFormat: codeFormat.name,
      category: category,
      safetyScore: safetyScore,
      // No fixed note: English text here would show in every language. The
      // `isBatch` flag below records where it came from.
      notes: notes,
      locationTag: locationTag,
      metadata: {
        'isBatch': true,
        'isSafeUrl': isSafeUrl,
        'payloadType': parsedPayload?.type.name,
      },
    );
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sreerajp_qr_studio/models/app_message.dart';
import 'package:sreerajp_qr_studio/services/media_scan_service.dart';
import 'package:sreerajp_qr_studio/models/code_content_type.dart';
import 'package:sreerajp_qr_studio/models/code_format.dart';
import 'package:sreerajp_qr_studio/models/decode_profile.dart';
import 'package:sreerajp_qr_studio/models/scanned_code.dart';
import 'package:sreerajp_qr_studio/services/barcode_decoder/barcode_decoder_service.dart';

/// Decoder that always fails, to reach the error paths.
class _ThrowingDecoder implements BarcodeDecoder {
  @override
  Future<List<ScannedCode>> decodeImageFile(
    String path, {
    List<CodeFormat> formats = CodeFormat.allReadable,
    DecodeProfile profile = DecodeProfile.thorough,
    int maxSymbols = 8,
  }) async => throw const FileSystemException('cannot read');

  @override
  Future<List<ScannedCode>> decodeEncodedImage(
    Uint8List encoded, {
    List<CodeFormat> formats = CodeFormat.allReadable,
    DecodeProfile profile = DecodeProfile.thorough,
    int maxSymbols = 8,
  }) async => throw const FileSystemException('cannot read');

  @override
  Future<List<ScannedCode>> decodePixels(DecodeRequest request) async =>
      throw const FileSystemException('cannot read');

  @override
  Future<List<ScannedCode>> decodeRgba(
    Uint8List rgba,
    int width,
    int height, {
    List<CodeFormat> formats = CodeFormat.allReadable,
    DecodeProfile profile = DecodeProfile.thorough,
    int maxSymbols = 8,
  }) async => throw const FileSystemException('cannot read');
}

void main() {
  group('PdfPageBarcode', () {
    test('instantiates correctly with page number and raw value', () {
      const pageBarcode = PdfPageBarcode(
        pageNumber: 3,
        rawValue: 'https://example.com/qr',
        format: CodeContentType.url,
      );

      expect(pageBarcode.pageNumber, equals(3));
      expect(pageBarcode.rawValue, equals('https://example.com/qr'));
      expect(pageBarcode.format, equals(CodeContentType.url));
    });
  });

  group('MediaScanResult', () {
    test('hasBarcodes returns false when empty', () {
      const result = MediaScanResult();
      expect(result.hasBarcodes, isFalse);
      expect(result.isPdf, isFalse);
      expect(result.errorMessage, isNull);
    });

    test('hasBarcodes returns true when pdfBarcodes is not empty', () {
      const result = MediaScanResult(
        isPdf: true,
        pdfBarcodes: [
          PdfPageBarcode(
            pageNumber: 1,
            rawValue: 'CODE128_TEST',
            format: CodeContentType.text,
          ),
        ],
      );

      expect(result.hasBarcodes, isTrue);
      expect(result.isPdf, isTrue);
      expect(result.pdfBarcodes.length, equals(1));
    });

    test('carries error message when parsing fails', () {
      const result = MediaScanResult(
        isPdf: true,
        errorMessage: AppMessage(AppMessageKey.mediaPdfPickFailed),
      );

      expect(result.hasBarcodes, isFalse);
      expect(result.errorMessage?.key, AppMessageKey.mediaPdfPickFailed);
    });
  });

  group('MediaScanService errors', () {
    test(
      'a PDF that cannot be opened gives a message with no raw error',
      () async {
        // A fake opener: real pdfx fails on Linux CI outside our try/catch.
        final service = MediaScanService(
          decoder: _ThrowingDecoder(),
          pdfOpener: (_) async =>
              throw const FileSystemException('cannot open'),
        );

        final result = await service.scanPdfFile('does_not_exist.pdf');

        expect(result.isPdf, isTrue);
        expect(result.hasBarcodes, isFalse);
        expect(result.errorMessage?.key, AppMessageKey.mediaPdfScanFailed);
        expect(result.errorMessage?.args, isEmpty);
      },
    );

    test(
      'an image that cannot be decoded gives a message with no raw error',
      () async {
        final service = MediaScanService(decoder: _ThrowingDecoder());

        final result = await service.scanImageFile(
          'does_not_exist.png',
          enableDistanceEnhancement: false,
        );

        expect(result.errorMessage?.key, AppMessageKey.mediaImageAnalyzeFailed);
        expect(result.errorMessage?.args, isEmpty);
      },
    );
  });
}

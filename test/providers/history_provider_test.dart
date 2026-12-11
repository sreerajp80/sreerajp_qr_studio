import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sreerajp_qr_studio/models/code_content_type.dart';
import 'package:sreerajp_qr_studio/models/code_format.dart';
import 'package:sreerajp_qr_studio/models/scan_record.dart';
import 'package:sreerajp_qr_studio/providers/history_provider.dart';
import 'package:sreerajp_qr_studio/services/history_database_schema.dart';
import 'package:sreerajp_qr_studio/services/history_database_service.dart';
import 'package:sreerajp_qr_studio/services/media_scan_service.dart';

import '../helpers/id_card_samples.dart';

class FakeFlutterSecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> _storage = {};

  @override
  Future<String?> read({
    required String key,
    AndroidOptions? aOptions,
    AppleOptions? iOptions,
    LinuxOptions? lOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
    WebOptions? webOptions,
  }) async {
    return _storage[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AndroidOptions? aOptions,
    AppleOptions? iOptions,
    LinuxOptions? lOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
    WebOptions? webOptions,
  }) async {
    if (value != null) {
      _storage[key] = value;
    } else {
      _storage.remove(key);
    }
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('HistoryProvider Tests', () {
    late HistoryProvider provider;

    setUp(() async {
      final fakeStorage = FakeFlutterSecureStorage();
      final inMemoryDb = await openDatabase(
        inMemoryDatabasePath,
        version: HistoryDatabaseSchema.version,
        onConfigure: HistoryDatabaseSchema.onConfigure,
        onCreate: HistoryDatabaseSchema.onCreate,
        onUpgrade: HistoryDatabaseSchema.onUpgrade,
      );

      final dbService = HistoryDatabaseService(
        secureStorage: fakeStorage,
        database: inMemoryDb,
      );
      await dbService.clearAll();

      provider = HistoryProvider(dbService: dbService);
    });

    tearDown(() async {
      await provider.clearAll();
    });

    test('addScanRecord inserts and notifies listeners', () async {
      final record = ScanRecord(
        id: 'p-1',
        timestamp: DateTime.now(),
        rawContent: 'https://flutter.dev',
        barcodeFormat: 'qrCode',
        category: 'url',
      );

      await provider.addScanRecord(record);

      expect(provider.totalCount, 1);
      expect(provider.records.first.rawContent, 'https://flutter.dev');
    });

    test('savePdfBarcodes saves each code once and reloads once', () async {
      var loads = 0;
      provider.addListener(() {
        if (provider.isLoading) loads++;
      });

      final saved = await provider.savePdfBarcodes(const [
        PdfPageBarcode(
          pageNumber: 1,
          rawValue: 'https://example.com/a',
          format: CodeContentType.url,
          codeFormat: CodeFormat.qrCode,
        ),
        PdfPageBarcode(
          pageNumber: 2,
          rawValue: kSampleUsIdCard,
          format: CodeContentType.driverLicense,
        ),
        PdfPageBarcode(
          pageNumber: 4,
          rawValue: 'Plain text code',
          format: CodeContentType.text,
        ),
      ], noteFor: (page) => 'page $page');

      // The ID card is never saved.
      expect(saved, 2);
      expect(loads, 1);
      expect(provider.totalCount, 2);
      final byContent = {for (final r in provider.records) r.rawContent: r};
      expect(byContent['https://example.com/a']!.notes, 'page 1');
      expect(byContent['https://example.com/a']!.category, 'pdf_scan');
      expect(byContent['https://example.com/a']!.barcodeFormat, 'qrCode');
      expect(byContent['Plain text code']!.notes, 'page 4');
      expect(provider.records.map((r) => r.id).toSet().length, 2);
    });

    test('search waits for typing to pause before it reloads', () async {
      await provider.addScanRecord(
        ScanRecord(
          id: 's-1',
          timestamp: DateTime.now(),
          rawContent: 'https://flutter.dev',
          barcodeFormat: 'qrCode',
          category: 'url',
        ),
      );
      var loads = 0;
      provider.addListener(() {
        if (provider.isLoading) loads++;
      });

      for (final q in ['n', 'no', 'nom', 'noma', 'nomatch']) {
        provider.setSearchQuery(q);
      }
      expect(loads, 0, reason: 'no search while typing');
      expect(provider.searchQuery, 'nomatch');

      await Future<void>.delayed(
        provider.searchDelay + const Duration(milliseconds: 200),
      );
      expect(loads, 1, reason: 'one search after the pause');
      expect(provider.records, isEmpty);
    });

    test('addScanRecord never saves ID card scans', () async {
      await provider.addScanRecord(
        ScanRecord(
          id: 'id-1',
          timestamp: DateTime.now(),
          rawContent: kSampleUsIdCard,
          barcodeFormat: 'pdf417',
          category: 'text',
        ),
      );

      expect(provider.totalCount, 0);
      expect(provider.records, isEmpty);
    });

    test('setCategory filters records', () async {
      await provider.addScanRecord(
        ScanRecord(
          id: 'url-1',
          timestamp: DateTime.now(),
          rawContent: 'https://site.com',
          barcodeFormat: 'qrCode',
          category: 'url',
        ),
      );
      await provider.addScanRecord(
        ScanRecord(
          id: 'wifi-1',
          timestamp: DateTime.now(),
          rawContent: 'WIFI:S:MyWifi;;',
          barcodeFormat: 'qrCode',
          category: 'wifi',
        ),
      );

      provider.setCategory('wifi');
      // Wait for async loadRecords triggered by setCategory
      await Future.delayed(const Duration(milliseconds: 50));

      expect(provider.records.length, 1);
      expect(provider.records.first.category, 'wifi');
    });

    test('toggleFavorite updates record state', () async {
      await provider.addScanRecord(
        ScanRecord(
          id: 'fav-p1',
          timestamp: DateTime.now(),
          rawContent: 'Sample',
          barcodeFormat: 'qrCode',
          category: 'text',
        ),
      );

      await provider.toggleFavorite('fav-p1');

      expect(provider.favoritesCount, 1);
      expect(provider.records.first.isFavorite, true);
    });

    test('updateSafetyScore saves the finished link check result', () async {
      final record = ScanRecord(
        id: 'p-safe',
        timestamp: DateTime.now(),
        rawContent: 'https://xn--pple-43d.com/login',
        barcodeFormat: 'url',
        category: 'url',
        metadata: const {'isStego': false, 'isSafeUrl': true},
      );
      await provider.addScanRecord(record);
      expect(provider.records.single.safetyScore, 100);

      await provider.updateSafetyScore(record, 40, false);

      final updated = provider.records.single;
      expect(updated.safetyScore, 40);
      expect(updated.metadata?['isSafeUrl'], false);
      expect(updated.metadata?['isStego'], false);
    });
  });
}

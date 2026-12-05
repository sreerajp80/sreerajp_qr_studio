import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sreerajp_qr_studio/models/scan_record.dart';
import 'package:sreerajp_qr_studio/screens/widgets/history_card.dart';

import '../../helpers/test_app.dart';

ScanRecord _record(
  String raw,
  String category, {
  int score = 100,
  String barcodeFormat = 'qrCode',
}) => ScanRecord(
  id: '1',
  timestamp: DateTime(2026, 12, 5, 10, 5),
  rawContent: raw,
  barcodeFormat: barcodeFormat,
  category: category,
  safetyScore: score,
);

Widget _host(ScanRecord record, Locale locale) => buildTestApp(
  locale: locale,
  home: Scaffold(
    body: HistoryCard(
      record: record,
      onTap: () {},
      onToggleFavorite: () {},
      onEditNotes: () {},
      onDelete: () {},
    ),
  ),
);

void main() {
  for (final locale in appTestLocales) {
    testWidgets('calendar row shows the summary and a localized type in '
        '${locale.languageCode}', (tester) async {
      final l10n = l10nFor(locale);
      await tester.pumpWidget(
        _host(
          _record(
            'BEGIN:VEVENT\nSUMMARY:Test Meeting\nEND:VEVENT',
            'calendar',
            barcodeFormat: 'calendarEvent',
          ),
          locale,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Test Meeting'), findsOneWidget);
      expect(
        find.textContaining(l10n.labelHistoryTypeCalendar),
        findsOneWidget,
      );
      expect(find.textContaining('CALENDAREVENT'), findsNothing);
      expect(find.textContaining('BEGIN:VEVENT'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a risky link shows the score badge and a warning icon', (
    tester,
  ) async {
    final l10n = l10nFor(const Locale('en'));
    await tester.pumpWidget(
      _host(
        _record('https://xn--pple-43d.com/login', 'url', score: 40),
        const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('xn--pple-43d.com/login'), findsOneWidget);
    expect(find.text(l10n.labelHistoryScoreBadge(40)), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
  });

  testWidgets('a safe link shows no badge', (tester) async {
    final l10n = l10nFor(const Locale('en'));
    await tester.pumpWidget(
      _host(_record('https://example.com/', 'url'), const Locale('en')),
    );
    await tester.pumpAndSettle();

    expect(find.text('example.com'), findsOneWidget);
    expect(find.text(l10n.labelHistoryScoreBadge(100)), findsNothing);
    expect(find.byIcon(Icons.link), findsOneWidget);
  });

  testWidgets('a Wi-Fi row never shows the password', (tester) async {
    await tester.pumpWidget(
      _host(
        _record('WIFI:S:HomeNet;T:WPA;P:secret123;;', 'wifi'),
        const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('HomeNet'), findsOneWidget);
    expect(find.textContaining('secret123'), findsNothing);
  });
}

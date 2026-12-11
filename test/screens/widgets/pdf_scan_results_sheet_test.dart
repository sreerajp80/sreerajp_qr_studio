import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sreerajp_qr_studio/models/code_content_type.dart';
import 'package:sreerajp_qr_studio/screens/widgets/pdf_scan_results_sheet.dart';
import 'package:sreerajp_qr_studio/services/media_scan_service.dart';

import '../../helpers/test_app.dart';

const _barcodes = [
  PdfPageBarcode(
    pageNumber: 1,
    rawValue: 'https://example.com',
    format: CodeContentType.url,
  ),
  PdfPageBarcode(
    pageNumber: 2,
    rawValue: 'Hello',
    format: CodeContentType.text,
  ),
];

/// A button that opens the PDF results in a bottom sheet, like the scanner.
Widget _launcher(ValueChanged<PdfPageBarcode> onSelect) => Builder(
  builder: (context) => Scaffold(
    body: Center(
      child: ElevatedButton(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) =>
              PdfScanResultsSheet(pdfBarcodes: _barcodes, onSelect: onSelect),
        ),
        child: const Text('open'),
      ),
    ),
  ),
);

void main() {
  for (final locale in appTestLocales) {
    testWidgets('type badges are translated in $locale', (tester) async {
      await tester.pumpWidget(
        buildTestApp(locale: locale, home: _launcher((_) {})),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final l10n = l10nFor(locale);
      expect(find.text(l10n.labelHistoryTypeUrl), findsOneWidget);
      expect(find.text(l10n.labelHistoryTypeText), findsOneWidget);
      expect(find.text('url'), findsNothing);
      expect(find.text('text'), findsNothing);
    });
  }

  testWidgets('opening one item keeps the list open', (tester) async {
    PdfPageBarcode? selected;
    await tester.pumpWidget(
      buildTestApp(home: _launcher((item) => selected = item)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Hello'));
    await tester.pumpAndSettle();

    expect(selected?.pageNumber, 2);
    expect(find.byType(PdfScanResultsSheet), findsOneWidget);
  });

  testWidgets('Save all has a real size for TalkBack', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(buildTestApp(home: _launcher((_) {})));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final l10n = l10nFor(const Locale('en'));
    final node = tester.getSemantics(
      find.ancestor(
        of: find.text(l10n.actionPdfSaveAll(_barcodes.length)),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    expect(node.rect.isEmpty, isFalse);
    expect(node.flagsCollection.isButton, isTrue);
    handle.dispose();
  });
}

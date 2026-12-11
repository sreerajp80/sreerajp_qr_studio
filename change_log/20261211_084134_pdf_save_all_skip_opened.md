# Change log — PDF "Save all" skips items that were already opened

Implements plan: `plans/20261211_083804_pdf_save_all_skip_opened.md`

## What changed

- `lib/screens/widgets/pdf_scan_results_sheet.dart`
  - The sheet is now a `StatefulWidget` and remembers which items were opened
    (opening an item saves it through the normal scan path).
  - "Save all" saves only the items not yet saved, then marks them saved. The
    button shows how many are left ("Save all (n)"). When none are left it is greyed
    out and says "All saved". The snackbar counts only the newly saved items.
  - The widget no longer builds `ScanRecord`s itself.
- `lib/providers/history_provider.dart`: new `savePdfBarcodes(barcodes, noteFor:)`.
  It builds the records (same fields as before: category `pdf_scan`, page note,
  unique ids), skips ID card data like `addScanRecord`, reloads history once instead
  of once per item, and returns how many were saved. The note text comes from the
  screen, so the provider holds no user-visible text.
- New string `labelPdfAllSaved`:

| en | ml | sa |
| --- | --- | --- |
| All saved | എല്ലാം സൂക്ഷിച്ചു | सर्वं रक्षितम् |

  The Malayalam form matches the existing "Save all" wording (സൂക്ഷിക്കുക). Please
  have a native reader check both translations.

## Tests

- `test/providers/history_provider_test.dart`: `savePdfBarcodes` saves each code
  once, skips ID card data, keeps page notes and format, uses unique ids, and reloads
  once.
- `test/screens/widgets/result_sheets_test.dart` (en / ml / sa): after opening one
  item, Save all saves only the other one; when every item is opened the button is
  disabled and shows "All saved".
- `flutter gen-l10n`, `dart format`, `flutter analyze` (no issues), `flutter test`
  (1,079 passed).

## Known limit (as in the plan)

- Each sheet starts fresh: scanning the same PDF again and pressing Save all can save
  items that were opened from the earlier sheet.

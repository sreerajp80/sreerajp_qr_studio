# PDF "Save all" skips items that were already opened

**Status:** completed

## Issue

In the PDF results sheet, opening an item runs the normal scan path, which saves it
to history. "Save all" then saves every item again, including the one already
opened, so that item is in history twice. "Save all" also builds the `ScanRecord`s
inside the widget (business logic in the UI), and reloads history once per item.

## Files to change

- `lib/screens/widgets/pdf_scan_results_sheet.dart`
- `lib/providers/history_provider.dart`
- `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` (+ `flutter gen-l10n` output)
- `test/screens/widgets/pdf_scan_results_sheet_test.dart`,
  `test/screens/widgets/result_sheets_test.dart`, `test/providers/history_provider_test.dart`

## Fix plan (user's idea: skip opened items)

1. `PdfScanResultsSheet` becomes a `StatefulWidget` that remembers which items were
   opened (a set of list positions). Opening an item adds it to the set.
2. "Save all" saves only the items not in the set, then marks them saved too.
   - The button shows how many are left: "Save all (n)".
   - When nothing is left it is disabled and says "All saved" (new key
     `labelPdfAllSaved`, in all 3 languages).
   - The snackbar counts only the newly saved items. The sheet still closes after
     saving, as today.
3. New `HistoryProvider.savePdfBarcodes(items, noteFor: …)` builds the records (same
   fields as today: category `pdf_scan`, page note, unique ids), inserts them, skips ID
   card data like `addScanRecord`, reloads history once, and returns how many were
   saved. The page note text still comes from the screen (`noteFor`), so the provider
   holds no user-visible text.
4. Tests:
   - provider: saves all given items, one reload, ID card data skipped, unique ids;
   - sheet: open one item, then Save all saves only the others; the count on the
     button drops; when all are opened the button is disabled and shows "All saved".

## Not changed

- Opening an item still saves it, like every other scan.
- An item opened in an earlier sheet (after scanning the same PDF again) is not
  tracked; each sheet starts fresh.

## Security impact

None. Same local history database, no new storage, network or permissions.

## Checks

`flutter gen-l10n`, `dart format .`, `flutter analyze`, `flutter test`. New Malayalam
and Sanskrit text flagged for native review in the change log.

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:sreerajp_qr_studio/l10n/content_type_labels.dart';
import 'package:sreerajp_qr_studio/l10n/gen/app_localizations.dart';
import 'package:sreerajp_qr_studio/providers/history_provider.dart';
import 'package:sreerajp_qr_studio/services/media_scan_service.dart';

class PdfScanResultsSheet extends StatefulWidget {
  final List<PdfPageBarcode> pdfBarcodes;
  final ValueChanged<PdfPageBarcode> onSelect;

  const PdfScanResultsSheet({
    super.key,
    required this.pdfBarcodes,
    required this.onSelect,
  });

  @override
  State<PdfScanResultsSheet> createState() => _PdfScanResultsSheetState();
}

class _PdfScanResultsSheetState extends State<PdfScanResultsSheet> {
  /// Positions of items already in history: opening an item saves it, so
  /// Save all skips those instead of saving them a second time.
  final Set<int> _saved = {};

  List<PdfPageBarcode> get pdfBarcodes => widget.pdfBarcodes;

  Future<void> _saveRemaining(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final historyProvider = Provider.of<HistoryProvider>(
      context,
      listen: false,
    );
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final remaining = [
      for (var i = 0; i < pdfBarcodes.length; i++)
        if (!_saved.contains(i)) i,
    ];
    setState(() => _saved.addAll(remaining));
    final count = await historyProvider.savePdfBarcodes([
      for (final i in remaining) pdfBarcodes[i],
    ], noteFor: l10n.bodyPdfScanNote);
    HapticFeedback.mediumImpact();
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.bodyPdfSavedToHistory(count))),
    );
    if (mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final remainingCount = pdfBarcodes.length - _saved.length;
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.7,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.picture_as_pdf, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    l10n.titlePdfResults(pdfBarcodes.length),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: l10n.actionClose,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              itemCount: pdfBarcodes.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = pdfBarcodes[index];
                return Card(
                  elevation: 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Text(
                        l10n.labelPdfPageBadge(item.pageNumber),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onPrimaryContainer,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    title: Text(
                      item.rawValue,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              contentTypeLabel(l10n, item.format),
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            l10n.labelPdfPage(item.pageNumber),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    // The list stays open under the result screen, so Back
                    // returns here and Save all is still there.
                    onTap: () {
                      setState(() => _saved.add(index));
                      widget.onSelect(item);
                    },
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            icon: Icon(remainingCount > 0 ? Icons.save_alt : Icons.check),
            label: Text(
              remainingCount > 0
                  ? l10n.actionPdfSaveAll(remainingCount)
                  : l10n.labelPdfAllSaved,
            ),
            onPressed: remainingCount > 0
                ? () => _saveRemaining(context)
                : null,
          ),
        ],
      ),
    );
  }
}

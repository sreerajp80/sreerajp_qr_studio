import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sreerajp_qr_studio/l10n/gen/app_localizations.dart';
import 'package:sreerajp_qr_studio/models/code_format.dart';
import 'package:sreerajp_qr_studio/models/safety_level.dart';
import 'package:sreerajp_qr_studio/models/scan_record.dart';
import 'package:sreerajp_qr_studio/screens/widgets/history_card.dart';
import 'package:sreerajp_qr_studio/widgets/secure_screen.dart';

/// Modal bottom sheet displaying detailed scan record metadata with note editing and location tagging.
class HistoryDetailSheet extends StatefulWidget {
  final ScanRecord record;
  final Function(String? notes, String? locationTag) onSave;

  const HistoryDetailSheet({
    super.key,
    required this.record,
    required this.onSave,
  });

  @override
  State<HistoryDetailSheet> createState() => _HistoryDetailSheetState();
}

class _HistoryDetailSheetState extends State<HistoryDetailSheet> {
  late TextEditingController _notesController;
  late TextEditingController _locationController;

  @override
  void initState() {
    super.initState();
    _notesController = TextEditingController(text: widget.record.notes ?? '');
    _locationController = TextEditingController(
      text: widget.record.locationTag ?? '',
    );
  }

  @override
  void dispose() {
    _notesController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  /// Readable name of the stored barcode format, or `null` to hide the chip
  /// (older rows stored the content type there, not the format).
  static String? formatLabel(AppLocalizations l10n, String stored) {
    if (stored == ScanRecord.airQrStreamFormat) {
      return l10n.labelFormatAirQrStream;
    }
    final format = CodeFormat.tryParse(stored);
    if (format == null || format == CodeFormat.unknown) return null;
    if (format == CodeFormat.qrCode) return l10n.labelFormatQrCode;
    return format.symbologyName;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final formatText = formatLabel(l10n, widget.record.barcodeFormat);
    final level = SafetyLevel.fromScore(widget.record.safetyScore);

    return SecureScreen(
      child: Container(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  // Takes only the room left, so the close button always
                  // stays on screen (long Malayalam title).
                  Expanded(
                    child: Text(
                      l10n.titleHistoryDetail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: l10n.actionClose,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(
                    label: Text(
                      HistoryCard.typeLabel(l10n, widget.record.category),
                    ),
                    backgroundColor: theme.colorScheme.primaryContainer,
                  ),
                  if (formatText != null)
                    Chip(
                      label: Text(formatText),
                      backgroundColor: theme.colorScheme.secondaryContainer,
                    ),
                  if (widget.record.isFromScreen)
                    Chip(
                      avatar: const Icon(Icons.screenshot_monitor, size: 16),
                      label: Text(l10n.labelHistorySourceScreen),
                    ),
                  Text(
                    l10n.labelHistorySafetyBadge(widget.record.safetyScore),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      // Same bands and colours as the result screen.
                      color: switch (level) {
                        SafetyLevel.safe => Colors.green.shade800,
                        SafetyLevel.caution => Colors.amber.shade900,
                        SafetyLevel.danger => Colors.red.shade700,
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                l10n.labelHistoryScannedContent,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SelectableText(
                  widget.record.rawContent,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              const SizedBox(height: 8),
              // Wraps to a second line when the labels are long (Malayalam,
              // Sanskrit) instead of running off the screen.
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.copy, size: 16),
                    label: Text(l10n.actionHistoryCopy),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: widget.record.rawContent),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.bodyCopiedToClipboard)),
                        );
                      }
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.share, size: 16),
                    label: Text(l10n.actionHistoryShare),
                    // ignore: deprecated_member_use
                    onPressed: () => Share.share(widget.record.rawContent),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _notesController,
                decoration: InputDecoration(
                  labelText: l10n.labelHistoryNotes,
                  hintText: l10n.helpHistoryNotes,
                  prefixIcon: const Icon(Icons.note_alt_outlined),
                  border: const OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _locationController,
                decoration: InputDecoration(
                  labelText: l10n.labelHistoryLocation,
                  hintText: l10n.helpHistoryLocation,
                  prefixIcon: const Icon(Icons.location_on_outlined),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.save),
                  label: Text(l10n.actionHistorySaveChanges),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: theme.colorScheme.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    final notes = _notesController.text.trim();
                    final loc = _locationController.text.trim();
                    widget.onSave(
                      notes.isEmpty ? null : notes,
                      loc.isEmpty ? null : loc,
                    );
                    Navigator.of(context).pop();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

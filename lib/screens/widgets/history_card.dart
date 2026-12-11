import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sreerajp_qr_studio/l10n/formatting_locale.dart';
import 'package:sreerajp_qr_studio/l10n/gen/app_localizations.dart';
import 'package:sreerajp_qr_studio/models/safety_level.dart';
import 'package:sreerajp_qr_studio/models/scan_record.dart';
import 'package:sreerajp_qr_studio/services/history_display_service.dart';
import 'package:sreerajp_qr_studio/services/secret_masker.dart';

/// Compact row for one scan history item: a readable title, the localized
/// type and time, a risk badge when the link checks found problems, and quick
/// actions.
class HistoryCard extends StatelessWidget {
  final ScanRecord record;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
  final VoidCallback onEditNotes;
  final VoidCallback onDelete;

  const HistoryCard({
    super.key,
    required this.record,
    required this.onTap,
    required this.onToggleFavorite,
    required this.onEditNotes,
    required this.onDelete,
  });

  IconData _getCategoryIcon(String category) {
    switch (category.toLowerCase()) {
      case 'url':
        return Icons.link;
      case 'wifi':
        return Icons.wifi;
      case 'contact':
        return Icons.person;
      case 'geo':
        return Icons.location_on;
      case 'calendar':
      case 'event':
        return Icons.event;
      case 'payment':
        return Icons.payment;
      case 'totp':
        return Icons.vpn_key;
      case 'email':
        return Icons.email;
      case 'phone':
        return Icons.phone;
      case 'sms':
        return Icons.sms;
      case 'applink':
        return Icons.launch;
      case 'productbarcode':
        return Icons.qr_code_scanner;
      case 'isbn':
        return Icons.menu_book;
      case 'idcard':
        return Icons.badge;
      case 'air_qr':
        return Icons.cell_tower;
      case 'barcode':
        return Icons.qr_code_2;
      default:
        return Icons.text_snippet;
    }
  }

  Color _getCategoryColor(BuildContext context, String category) {
    final theme = Theme.of(context);
    switch (category.toLowerCase()) {
      case 'url':
        return Colors.blue;
      case 'wifi':
        return Colors.green;
      case 'contact':
        return Colors.orange;
      case 'geo':
        return Colors.redAccent;
      case 'calendar':
      case 'event':
        return Colors.teal;
      case 'payment':
        return Colors.deepPurple;
      case 'totp':
        return Colors.amber.shade800;
      case 'email':
        return Colors.orange.shade700;
      case 'phone':
        return Colors.teal.shade700;
      case 'sms':
        return Colors.indigo.shade700;
      case 'applink':
        return Colors.green.shade700;
      case 'productbarcode':
        return Colors.amber.shade800;
      case 'isbn':
        return Colors.brown.shade700;
      case 'idcard':
        return Colors.blueGrey;
      case 'barcode':
        return Colors.indigo;
      default:
        return theme.colorScheme.secondary;
    }
  }

  /// Localized, singular name of the record's type, for the row's second line.
  static String typeLabel(AppLocalizations l10n, String category) {
    switch (category.toLowerCase()) {
      case 'url':
        return l10n.labelHistoryTypeUrl;
      case 'wifi':
        return l10n.labelHistoryTypeWifi;
      case 'contact':
        return l10n.labelHistoryTypeContact;
      case 'geo':
        return l10n.labelHistoryTypeGeo;
      case 'calendar':
      case 'event':
        return l10n.labelHistoryTypeCalendar;
      case 'payment':
        return l10n.labelHistoryTypePayment;
      case 'totp':
        return l10n.labelHistoryTypeTotp;
      case 'email':
        return l10n.labelHistoryTypeEmail;
      case 'phone':
        return l10n.labelHistoryTypePhone;
      case 'sms':
        return l10n.labelHistoryTypeSms;
      case 'applink':
        return l10n.labelHistoryTypeAppLink;
      case 'productbarcode':
        return l10n.labelHistoryTypeProduct;
      case 'isbn':
        return l10n.labelHistoryTypeIsbn;
      case 'idcard':
        return l10n.labelHistoryTypeIdCard;
      case 'air_qr':
        return l10n.titleAirQrDetected;
      case 'barcode':
        return l10n.labelHistoryTypeBarcode;
      default:
        return l10n.labelHistoryTypeText;
    }
  }

  /// Formats the scan time using the reader's own locale, so the 12- or
  /// 24-hour clock follows the device language. The date is shown by the
  /// day header above the row.
  String _formatTime(AppLocalizations l10n, DateTime dt) {
    // intl has no Sanskrit date data; fall back so the row never throws.
    final locale = formattingLocale(Locale(l10n.localeName));
    return DateFormat.jm(locale).format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final score = record.safetyScore;
    final level = SafetyLevel.fromScore(score);
    // Same bands as the result screen: only caution and danger get a badge.
    final isRisky = level != SafetyLevel.safe;
    final isDangerous = level == SafetyLevel.danger;
    final riskColor = isDangerous ? Colors.red.shade700 : Colors.amber.shade800;
    final leadColor = isRisky
        ? riskColor
        : _getCategoryColor(context, record.category);
    final leadIcon = isRisky
        ? Icons.warning_amber_rounded
        : _getCategoryIcon(record.category);
    final title =
        HistoryDisplayService.titleFor(record) ??
        SecretMasker.maskForDisplay(record.rawContent);
    final secondary = theme.colorScheme.onSurfaceVariant;
    final hasNotes = record.notes != null && record.notes!.isNotEmpty;
    final hasLocation =
        record.locationTag != null && record.locationTag!.isNotEmpty;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: leadColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(leadIcon, color: leadColor, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (isRisky) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: isDangerous
                                ? Colors.red.shade100
                                : Colors.amber.shade100,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            l10n.labelHistoryScoreBadge(score),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isDangerous
                                  ? Colors.red.shade900
                                  : Colors.amber.shade900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          l10n.bodyHistoryRowMeta(
                            typeLabel(l10n, record.category),
                            _formatTime(l10n, record.timestamp),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: secondary,
                          ),
                        ),
                      ),
                      if (record.isFromScreen) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: l10n.labelHistorySourceScreen,
                          child: Icon(
                            Icons.screenshot_monitor,
                            size: 14,
                            color: secondary,
                            semanticLabel: l10n.labelHistorySourceScreen,
                          ),
                        ),
                      ],
                      if (hasLocation) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: record.locationTag!,
                          child: Icon(
                            Icons.location_on,
                            size: 14,
                            color: secondary,
                            semanticLabel: record.locationTag,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (hasNotes) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          Icons.note_alt_outlined,
                          size: 14,
                          color: secondary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            record.notes!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: secondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              icon: Icon(
                record.isFavorite ? Icons.star : Icons.star_border,
                color: record.isFavorite ? Colors.amber.shade700 : secondary,
              ),
              onPressed: onToggleFavorite,
              tooltip: record.isFavorite
                  ? l10n.tooltipHistoryUnstar
                  : l10n.tooltipHistoryStar,
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              tooltip: l10n.tooltipMoreOptions,
              onSelected: (value) async {
                if (value == 'edit') {
                  onEditNotes();
                } else if (value == 'copy') {
                  await Clipboard.setData(
                    ClipboardData(text: record.rawContent),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.bodyCopiedToClipboard)),
                    );
                  }
                } else if (value == 'share') {
                  // ignore: deprecated_member_use
                  await Share.share(record.rawContent);
                } else if (value == 'delete') {
                  onDelete();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(
                        Icons.edit,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      const SizedBox(width: 8),
                      Text(l10n.actionHistoryEditNotes),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'copy',
                  child: Row(
                    children: [
                      Icon(
                        Icons.copy,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      const SizedBox(width: 8),
                      Text(l10n.tooltipHistoryCopyString),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'share',
                  child: Row(
                    children: [
                      Icon(
                        Icons.share,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      const SizedBox(width: 8),
                      Text(l10n.actionHistoryShare),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(
                        Icons.delete,
                        color: Theme.of(context).colorScheme.error,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l10n.actionHistoryDelete,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

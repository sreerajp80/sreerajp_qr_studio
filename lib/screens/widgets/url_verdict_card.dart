import 'package:material_ui/material_ui.dart';
import 'package:sreerajp_qr_studio/l10n/gen/app_localizations.dart';
import 'package:sreerajp_qr_studio/models/safety_level.dart';
import 'package:sreerajp_qr_studio/widgets/safety_level_style.dart';

/// Short safety verdict for a scanned link, shown near the top of the result
/// screen so the user sees it next to the actions. The full check list lives
/// further down; [onSeeDetails] scrolls to it.
class UrlVerdictCard extends StatelessWidget {
  final bool isLoading;

  /// Number of real findings (failed checks that did finish).
  final int failedCount;

  /// Safety score, 0 to 100. Its [SafetyLevel] sets the card colour, the
  /// same rule History uses.
  final int score;

  /// Number of checks that ran and passed (skipped checks not counted).
  final int passedCount;

  /// Number of checks that actually ran (skipped checks not counted).
  final int ranCount;

  /// Localized name of the first failed check, if any.
  final String? firstFailedName;

  final bool activeProbing;
  final VoidCallback? onSeeDetails;

  const UrlVerdictCard({
    super.key,
    required this.isLoading,
    required this.failedCount,
    required this.passedCount,
    required this.ranCount,
    required this.activeProbing,
    this.score = 100,
    this.firstFailedName,
    this.onSeeDetails,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasIssues = failedCount > 0;
    final level = SafetyLevel.fromScore(score);
    final style = SafetyLevelStyle.of(level);

    final MaterialColor tone = isLoading ? Colors.blue : style.tone;
    final Color background = isDark
        ? (isLoading ? const Color(0xFF0D253F) : style.background(isDark))
        : tone[50]!;
    final Color border = isDark ? tone[700]! : tone[200]!;
    final Color strong = isDark ? tone[200]! : tone[900]!;
    final Color soft = isDark ? tone[300]! : tone[800]!;

    final headline = isLoading
        ? l10n.bodyVerdictChecking
        : !hasIssues
        ? l10n.bodyVerdictNoIssues
        : level == SafetyLevel.safe
        ? l10n.bodyVerdictMinorNotes(failedCount)
        : l10n.bodyVerdictIssuesFound(failedCount);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isLoading)
            const Padding(
              padding: EdgeInsets.all(2),
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            Icon(style.icon, color: soft, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: strong,
                  ),
                ),
                if (!isLoading && firstFailedName != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    firstFailedName!,
                    style: TextStyle(fontSize: 13, color: soft),
                  ),
                ],
                if (!isLoading) ...[
                  const SizedBox(height: 4),
                  Text(
                    l10n.labelHistorySafetyBadge(score),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: strong,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${l10n.bodyVerdictChecksPassed(passedCount, ranCount)}'
                    ' · '
                    '${activeProbing ? l10n.labelVerdictModeActive : l10n.labelVerdictModePrivate}',
                    style: TextStyle(fontSize: 12, color: soft),
                  ),
                ],
                if (!isLoading && onSeeDetails != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: onSeeDetails,
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 36),
                        foregroundColor: strong,
                      ),
                      child: Text(l10n.actionVerdictSeeDetails),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:sreerajp_qr_studio/l10n/app_message_text.dart';
import 'package:sreerajp_qr_studio/l10n/gen/app_localizations.dart';
import 'package:sreerajp_qr_studio/models/safety_check_result.dart';
import 'package:sreerajp_qr_studio/models/safety_level.dart';
import 'package:sreerajp_qr_studio/widgets/safety_level_style.dart';

/// One link safety check result: its name and message, coloured by what it
/// means. Passed is green; a finding is amber or red by its severity; a check
/// that could not finish is grey. Used by the result screen and CodeForge.
class SafetyCheckTile extends StatelessWidget {
  final SafetyCheckResult check;

  const SafetyCheckTile({super.key, required this.check});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final MaterialColor tone;
    final IconData icon;
    if (check.passed) {
      tone = SafetyLevelStyle.of(SafetyLevel.safe).tone;
      icon = Icons.check_circle;
    } else if (check.isInconclusive) {
      tone = Colors.blueGrey;
      icon = Icons.help_outline;
    } else {
      final style = SafetyLevelStyle.ofSeverity(check.severity);
      tone = style.tone;
      icon = check.severity.index >= SafetySeverity.high.index
          ? Icons.error
          : Icons.warning_amber_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? tone[900]!.withValues(alpha: 0.35) : tone[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isDark ? tone[800]! : tone[200]!),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: isDark ? tone[300] : tone[800]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appMessageText(l10n, check.checkName),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? tone[200] : tone[900],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  appMessageText(l10n, check.message),
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? tone[300] : tone[900],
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

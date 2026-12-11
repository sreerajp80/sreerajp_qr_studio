import 'package:material_ui/material_ui.dart';
import 'package:sreerajp_qr_studio/models/safety_check_result.dart';
import 'package:sreerajp_qr_studio/models/safety_level.dart';

/// Colours and icon for a [SafetyLevel]. Every screen that shows a link's
/// safety uses this, so one score always gets one colour: green (safe),
/// amber (caution) or red (danger).
class SafetyLevelStyle {
  final MaterialColor tone;
  final IconData icon;

  const SafetyLevelStyle._(this.tone, this.icon);

  factory SafetyLevelStyle.of(SafetyLevel level) {
    switch (level) {
      case SafetyLevel.safe:
        return const SafetyLevelStyle._(Colors.green, Icons.verified_user);
      case SafetyLevel.caution:
        return const SafetyLevelStyle._(
          Colors.amber,
          Icons.warning_amber_rounded,
        );
      case SafetyLevel.danger:
        return const SafetyLevelStyle._(Colors.red, Icons.gpp_bad_outlined);
    }
  }

  factory SafetyLevelStyle.ofScore(int score) =>
      SafetyLevelStyle.of(SafetyLevel.fromScore(score));

  /// Style for one finding: low notes are amber, high and critical are red.
  factory SafetyLevelStyle.ofSeverity(SafetySeverity severity) {
    switch (severity) {
      case SafetySeverity.none:
      case SafetySeverity.low:
      case SafetySeverity.medium:
        return SafetyLevelStyle.of(SafetyLevel.caution);
      case SafetySeverity.high:
      case SafetySeverity.critical:
        return SafetyLevelStyle.of(SafetyLevel.danger);
    }
  }

  /// Text and icon colour that reads well on the normal background.
  Color strong(bool isDark) => isDark ? tone[200]! : tone[900]!;

  /// Softer text colour for second lines.
  Color soft(bool isDark) => isDark ? tone[300]! : tone[800]!;

  /// Card background.
  Color background(bool isDark) =>
      isDark ? tone[900]!.withValues(alpha: 0.35) : tone[50]!;

  /// Card border.
  Color border(bool isDark) => isDark ? tone[700]! : tone[300]!;
}

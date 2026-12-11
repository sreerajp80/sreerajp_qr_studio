/// The one colour band for a link's safety score, used by every screen
/// (result, history, batch, CodeForge, AR CodeVision), so the same score
/// always gets the same colour.
enum SafetyLevel {
  /// Score 80 to 100: green.
  safe,

  /// Score 60 to 79: amber.
  caution,

  /// Score 0 to 59: red.
  danger;

  /// Lowest score that still counts as [safe].
  static const int safeFrom = 80;

  /// Lowest score that still counts as [caution].
  static const int cautionFrom = 60;

  static SafetyLevel fromScore(int score) {
    if (score >= safeFrom) return SafetyLevel.safe;
    if (score >= cautionFrom) return SafetyLevel.caution;
    return SafetyLevel.danger;
  }
}

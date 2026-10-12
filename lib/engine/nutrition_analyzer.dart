import '../models/nutrition_flag.dart';

/// NutritionAnalyzer
/// ──────────────────
/// Applies WHO/FSSAI traffic-light thresholds (per 100g) to an
/// OpenFoodFacts nutriments map and returns a list of NutritionFlag items.
///
/// Thresholds (per 100g):
///   Sugar         green <5g     | yellow 5–15g  | red >15g
///   Sodium        green <0.1g   | yellow 0.1–0.6g | red >0.6g
///   Fat           green <3g     | yellow 3–20g  | red >20g
///   Saturated Fat green <1.5g   | yellow 1.5–5g  | red >5g
///
/// OpenFoodFacts keys used:
///   sugars_100g, sodium_100g, fat_100g, saturated-fat_100g
///
/// Returns an empty list if the nutriments map is null/empty.
/// Never throws — missing values default to 0.0 (treated as green).

class NutritionAnalyzer {
  static const _sugarKey = 'sugars_100g';
  static const _sodiumKey = 'sodium_100g';
  static const _fatKey = 'fat_100g';
  static const _satFatKey = 'saturated-fat_100g';

  List<NutritionFlag> analyze(Map<String, dynamic>? nutriments) {
    if (nutriments == null || nutriments.isEmpty) return [];

    final flags = <NutritionFlag>[];

    // Sugar
    final sugar = _safeDouble(nutriments, _sugarKey);
    flags.add(NutritionFlag(
      label: 'Sugar',
      value: sugar,
      unit: 'g',
      severity: _sugarSeverity(sugar),
      message: _sugarMessage(sugar),
      nutrientKey: _sugarKey,
    ));

    // Sodium
    final sodium = _safeDouble(nutriments, _sodiumKey);
    flags.add(NutritionFlag(
      label: 'Sodium',
      value: sodium,
      unit: 'g',
      severity: _sodiumSeverity(sodium),
      message: _sodiumMessage(sodium),
      nutrientKey: _sodiumKey,
    ));

    // Total Fat
    final fat = _safeDouble(nutriments, _fatKey);
    flags.add(NutritionFlag(
      label: 'Fat',
      value: fat,
      unit: 'g',
      severity: _fatSeverity(fat),
      message: _fatMessage(fat),
      nutrientKey: _fatKey,
    ));

    // Saturated Fat
    final satFat = _safeDouble(nutriments, _satFatKey);
    flags.add(NutritionFlag(
      label: 'Saturated Fat',
      value: satFat,
      unit: 'g',
      severity: _satFatSeverity(satFat),
      message: _satFatMessage(satFat),
      nutrientKey: _satFatKey,
    ));

    return flags;
  }

  // ── Severity classifiers ──────────────────────────────────────

  NutritionSeverity _sugarSeverity(double v) {
    if (v > 15) return NutritionSeverity.red;
    if (v >= 5) return NutritionSeverity.yellow;
    return NutritionSeverity.green;
  }

  NutritionSeverity _sodiumSeverity(double v) {
    if (v > 0.6) return NutritionSeverity.red;
    if (v >= 0.1) return NutritionSeverity.yellow;
    return NutritionSeverity.green;
  }

  NutritionSeverity _fatSeverity(double v) {
    if (v > 20) return NutritionSeverity.red;
    if (v >= 3) return NutritionSeverity.yellow;
    return NutritionSeverity.green;
  }

  NutritionSeverity _satFatSeverity(double v) {
    if (v > 5) return NutritionSeverity.red;
    if (v >= 1.5) return NutritionSeverity.yellow;
    return NutritionSeverity.green;
  }

  // ── Human-readable messages ───────────────────────────────────

  String _sugarMessage(double v) {
    if (v > 15) return 'High sugar content (${_fmt(v)}g/100g)';
    if (v >= 5) return 'Moderate sugar content (${_fmt(v)}g/100g)';
    return 'Low sugar (${_fmt(v)}g/100g)';
  }

  String _sodiumMessage(double v) {
    if (v > 0.6) return 'High sodium — watch blood pressure (${_fmtMg(v)} mg/100g)';
    if (v >= 0.1) return 'Moderate sodium (${_fmtMg(v)} mg/100g)';
    return 'Low sodium (${_fmtMg(v)} mg/100g)';
  }

  String _fatMessage(double v) {
    if (v > 20) return 'High fat content (${_fmt(v)}g/100g)';
    if (v >= 3) return 'Moderate fat (${_fmt(v)}g/100g)';
    return 'Low fat (${_fmt(v)}g/100g)';
  }

  String _satFatMessage(double v) {
    if (v > 5) return 'High saturated fat — cardiovascular risk (${_fmt(v)}g/100g)';
    if (v >= 1.5) return 'Moderate saturated fat (${_fmt(v)}g/100g)';
    return 'Low saturated fat (${_fmt(v)}g/100g)';
  }

  // ── Helpers ───────────────────────────────────────────────────

  double _safeDouble(Map<String, dynamic> map, String key) {
    try {
      final val = map[key];
      if (val == null) return 0.0;
      return (val as num).toDouble();
    } catch (_) {
      return 0.0;
    }
  }

  String _fmt(double v) => v.toStringAsFixed(1);

  /// Convert g to mg for display
  String _fmtMg(double grams) => (grams * 1000).toStringAsFixed(0);
}

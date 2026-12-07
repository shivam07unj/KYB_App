import '../models/nutrition_flag.dart';

/// Result of [NutritionAnalyzer.analyze], explicitly tracking whether
/// quantitative nutrition values were available for the scan.
class NutritionAnalysisResult {
  final bool available;
  final List<NutritionFlag> flags;

  const NutritionAnalysisResult({
    required this.available,
    required this.flags,
  });
}

/// NutritionAnalyzer
/// ──────────────────
/// Applies WHO/FSSAI traffic-light thresholds (per 100g) to an
/// OpenFoodFacts nutriments map and returns a [NutritionAnalysisResult].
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
/// Accepts both numeric and string values via `num.tryParse`.
/// Returns `available: false` with an empty list if nutriments is null,
/// empty, or contains none of the tracked nutrient keys as valid numbers.
class NutritionAnalyzer {
  static const _sugarKey = 'sugars_100g';
  static const _sodiumKey = 'sodium_100g';
  static const _fatKey = 'fat_100g';
  static const _satFatKey = 'saturated-fat_100g';

  NutritionAnalysisResult analyze(Map<String, dynamic>? nutriments) {
    if (nutriments == null || nutriments.isEmpty) {
      return const NutritionAnalysisResult(available: false, flags: []);
    }

    final parsedSugar = _parseDouble(nutriments, _sugarKey);
    final parsedSodium = _parseDouble(nutriments, _sodiumKey);
    final parsedFat = _parseDouble(nutriments, _fatKey);
    final parsedSatFat = _parseDouble(nutriments, _satFatKey);

    if (parsedSugar == null &&
        parsedSodium == null &&
        parsedFat == null &&
        parsedSatFat == null) {
      return const NutritionAnalysisResult(available: false, flags: []);
    }

    final sugar = parsedSugar ?? 0.0;
    final sodium = parsedSodium ?? 0.0;
    final fat = parsedFat ?? 0.0;
    final satFat = parsedSatFat ?? 0.0;

    final flags = <NutritionFlag>[
      NutritionFlag(
        label: 'Sugar',
        value: sugar,
        unit: 'g',
        severity: _sugarSeverity(sugar),
        message: _sugarMessage(sugar),
        nutrientKey: _sugarKey,
      ),
      NutritionFlag(
        label: 'Sodium',
        value: sodium,
        unit: 'g',
        severity: _sodiumSeverity(sodium),
        message: _sodiumMessage(sodium),
        nutrientKey: _sodiumKey,
      ),
      NutritionFlag(
        label: 'Fat',
        value: fat,
        unit: 'g',
        severity: _fatSeverity(fat),
        message: _fatMessage(fat),
        nutrientKey: _fatKey,
      ),
      NutritionFlag(
        label: 'Saturated Fat',
        value: satFat,
        unit: 'g',
        severity: _satFatSeverity(satFat),
        message: _satFatMessage(satFat),
        nutrientKey: _satFatKey,
      ),
    ];

    return NutritionAnalysisResult(available: true, flags: flags);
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
    if (v > 0.6) {
      return 'High sodium — watch blood pressure (${_fmtMg(v)} mg/100g)';
    }
    if (v >= 0.1) return 'Moderate sodium (${_fmtMg(v)} mg/100g)';
    return 'Low sodium (${_fmtMg(v)} mg/100g)';
  }

  String _fatMessage(double v) {
    if (v > 20) return 'High fat content (${_fmt(v)}g/100g)';
    if (v >= 3) return 'Moderate fat (${_fmt(v)}g/100g)';
    return 'Low fat (${_fmt(v)}g/100g)';
  }

  String _satFatMessage(double v) {
    if (v > 5) {
      return 'High saturated fat — cardiovascular risk (${_fmt(v)}g/100g)';
    }
    if (v >= 1.5) return 'Moderate saturated fat (${_fmt(v)}g/100g)';
    return 'Low saturated fat (${_fmt(v)}g/100g)';
  }

  // ── Helpers ───────────────────────────────────────────────────

  double? _parseDouble(Map<String, dynamic> map, String key) {
    final val = map[key];
    if (val == null) return null;
    if (val is num) return val.toDouble();
    return num.tryParse(val.toString().trim())?.toDouble();
  }

  String _fmt(double v) => v.toStringAsFixed(1);

  /// Convert g to mg for display
  String _fmtMg(double grams) => (grams * 1000).toStringAsFixed(0);
}

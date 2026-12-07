/// NutriScoreCalculator
/// ────────────────────
/// Calculates Nutri-Score raw points and letter grade (A, B, C, D, or E)
/// from OpenFoodFacts nutritional data per 100g / 100ml.
///
/// Negative points (bad): energy, sugars, saturated fat, sodium
/// Positive points (good): fiber, proteins
/// Raw Points = Negative - Positive
///
/// Grades:
///   A: <= -1
///   B: <= 2
///   C: <= 10
///   D: <= 18
///   E: > 18
class NutriScoreCalculator {
  /// Returns raw Nutri-Score points (`negative - positive`), supporting both
  /// solid food and stricter beverage energy/sugar thresholds.
  int calculateRawPoints(
    Map<String, dynamic>? nutriments, {
    bool isBeverage = false,
  }) {
    if (nutriments == null || nutriments.isEmpty) return 0;

    final energyKj = _resolveEnergyKj(nutriments);
    final sugars = _safeDouble(nutriments, 'sugars_100g');
    final satFat = _safeDouble(nutriments, 'saturated-fat_100g');
    final sodium = _safeDouble(nutriments, 'sodium_100g');

    final actualFiber = _safeDouble(nutriments, 'fiber_100g');
    final proteins = _safeDouble(nutriments, 'proteins_100g');

    final int negativePoints = (isBeverage
            ? _beverageEnergyPoints(energyKj)
            : _energyPoints(energyKj)) +
        (isBeverage ? _beverageSugarPoints(sugars) : _sugarPoints(sugars)) +
        _satFatPoints(satFat) +
        _sodiumPoints(sodium);

    final int positivePoints =
        _fiberPoints(actualFiber) + _proteinPoints(proteins);

    return negativePoints - positivePoints;
  }

  String calculate(
    Map<String, dynamic>? nutriments, {
    bool isBeverage = false,
  }) {
    if (nutriments == null || nutriments.isEmpty) return 'C';

    final score = calculateRawPoints(nutriments, isBeverage: isBeverage);

    if (score <= -1) return 'A';
    if (score <= 2) return 'B';
    if (score <= 10) return 'C';
    if (score <= 18) return 'D';
    return 'E';
  }

  // ── Scorer Functions ──────────────────────────────────────────

  int _energyPoints(double v) {
    if (v < 335) return 0;
    if (v < 670) return 1;
    if (v < 1005) return 2;
    if (v < 1340) return 3;
    if (v < 1675) return 4;
    if (v < 2010) return 5;
    if (v < 2345) return 6;
    if (v < 2680) return 7;
    if (v < 3015) return 8;
    if (v < 3350) return 9;
    return 10;
  }

  int _beverageEnergyPoints(double v) {
    if (v <= 0) return 0;
    if (v < 30) return 1;
    if (v < 60) return 2;
    if (v < 90) return 3;
    if (v < 120) return 4;
    if (v < 150) return 5;
    if (v < 180) return 6;
    if (v < 210) return 7;
    if (v < 240) return 8;
    if (v < 270) return 9;
    return 10;
  }

  int _sugarPoints(double v) {
    if (v < 4.5) return 0;
    if (v < 9) return 1;
    if (v < 13.5) return 2;
    if (v < 18) return 3;
    if (v < 22.5) return 4;
    if (v < 27) return 5;
    if (v < 31) return 6;
    if (v < 36) return 7;
    if (v < 40) return 8;
    if (v < 45) return 9;
    return 10;
  }

  int _beverageSugarPoints(double v) {
    if (v <= 0) return 0;
    if (v < 1.5) return 1;
    if (v < 3.0) return 2;
    if (v < 4.5) return 3;
    if (v < 6.0) return 4;
    if (v < 7.5) return 5;
    if (v < 9.0) return 6;
    if (v < 10.5) return 7;
    if (v < 12.0) return 8;
    if (v < 13.5) return 9;
    return 10;
  }

  int _satFatPoints(double v) {
    if (v < 1) return 0;
    if (v < 2) return 1;
    if (v < 3) return 2;
    if (v < 4) return 3;
    if (v < 5) return 4;
    if (v < 6) return 5;
    if (v < 7) return 6;
    if (v < 8) return 7;
    if (v < 9) return 8;
    if (v < 10) return 9;
    return 10;
  }

  int _sodiumPoints(double v) {
    if (v < 0.09) return 0;
    if (v < 0.18) return 1;
    if (v < 0.27) return 2;
    if (v < 0.36) return 3;
    if (v < 0.45) return 4;
    if (v < 0.54) return 5;
    if (v < 0.63) return 6;
    if (v < 0.72) return 7;
    if (v < 0.81) return 8;
    if (v < 0.9) return 9;
    return 10;
  }

  int _fiberPoints(double v) {
    if (v < 0.9) return 0;
    if (v < 1.9) return 1;
    if (v < 2.8) return 2;
    if (v < 3.7) return 3;
    if (v < 4.7) return 4;
    return 5;
  }

  int _proteinPoints(double v) {
    if (v < 1.6) return 0;
    if (v < 3.2) return 1;
    if (v < 4.8) return 2;
    if (v < 6.4) return 3;
    if (v < 8) return 4;
    return 5;
  }

  // ── Helpers ───────────────────────────────────────────────────

  double _resolveEnergyKj(Map<String, dynamic> map) {
    final kj = _tryDouble(map, 'energy_100g');
    if (kj != null) return kj;
    final kcal = _tryDouble(map, 'energy-kcal_100g');
    if (kcal != null) return kcal * 4.184;
    return 0.0;
  }

  double _safeDouble(Map<String, dynamic> map, String key) =>
      _tryDouble(map, key) ?? 0.0;

  double? _tryDouble(Map<String, dynamic> map, String key) {
    final val = map[key];
    if (val == null) return null;
    if (val is num) return val.toDouble();
    return num.tryParse(val.toString().trim())?.toDouble();
  }
}

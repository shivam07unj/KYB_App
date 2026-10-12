import 'package:flutter/material.dart';

/// NutriScoreCalculator
/// ────────────────────
/// Calculates a simplified Nutri-Score (A, B, C, D, or E) based on
/// OpenFoodFacts nutritional data per 100g.
///
/// Negative points (bad): energy, sugars, saturated fat, sodium
/// Positive points (good): fiber, proteins
/// Final Score = Negative - Positive
///
/// Grades:
///   A: <= -1
///   B: <= 2
///   C: <= 10
///   D: <= 18
///   E: > 18

class NutriScoreCalculator {
  String calculate(Map<String, dynamic>? nutriments) {
    if (nutriments == null || nutriments.isEmpty) return 'C'; // unknown flag

    // Negative components
    final energy = _safeDouble(nutriments, 'energy_100g'); // often in kJ
    final sugars = _safeDouble(nutriments, 'sugars_100g');
    final satFat = _safeDouble(nutriments, 'saturated-fat_100g');
    final sodium = _safeDouble(nutriments, 'sodium_100g');

    // Positive components
    final fiber = _safeDouble(nutriments, 'fiber_100g') +
        _safeDouble(nutriments, 'proteins_100g'); // Fallback if no raw fiber/protein maps accurately
        // Note: Let's extract them properly:
    final actualFiber = _safeDouble(nutriments, 'fiber_100g');
    final proteins = _safeDouble(nutriments, 'proteins_100g');

    int negativePoints =
        _energyPoints(energy) +
        _sugarPoints(sugars) +
        _satFatPoints(satFat) +
        _sodiumPoints(sodium);

    int positivePoints =
        _fiberPoints(actualFiber) +
        _proteinPoints(proteins);

    final score = negativePoints - positivePoints;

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

  int _sugarPoints(double v) {
    if (v < 4.5) return 0;
    if (v < 9) return 1;
    if (v < 13.5) return 2;
    if (v < 18) return 3;
    if (v < 22.5) return 4;
    if (v < 27) return 5;
    return 6;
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

  double _safeDouble(Map<String, dynamic> map, String key) {
    try {
      final val = map[key];
      if (val == null) return 0.0;
      return (val as num).toDouble();
    } catch (_) {
      return 0.0;
    }
  }
}

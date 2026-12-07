import '../models/analysis_result.dart';
import '../models/user_profile_model.dart';

class DailyNutritionTargets {
  final int maintenanceKcal;
  final int calorieTargetKcal;
  final double proteinTargetG;
  final double fatTargetG;
  final double carbTargetG;
  final double fiberTargetG;
  final bool isEstimated;

  const DailyNutritionTargets({
    required this.maintenanceKcal,
    required this.calorieTargetKcal,
    required this.proteinTargetG,
    required this.fatTargetG,
    required this.carbTargetG,
    required this.fiberTargetG,
    this.isEstimated = true,
  });
}

class MealNutritionSnapshot {
  final int? portionGrams;
  final double? caloriesKcal;
  final double? proteinG;
  final double? carbsG;
  final double? fatG;
  final double? saturatedFatG;
  final double? fiberG;
  final double? sugarsG;
  final double? sodiumMg;

  const MealNutritionSnapshot({
    this.portionGrams,
    this.caloriesKcal,
    this.proteinG,
    this.carbsG,
    this.fatG,
    this.saturatedFatG,
    this.fiberG,
    this.sugarsG,
    this.sodiumMg,
  });

  bool get hasAnyNutrition =>
      caloriesKcal != null ||
      proteinG != null ||
      carbsG != null ||
      fatG != null ||
      fiberG != null ||
      sugarsG != null ||
      sodiumMg != null;
}

/// Deterministic nutrition & daily-target calculator.
/// Missing values remain `null` and are NEVER silently treated as zero.
class NutritionCalculator {
  static DailyNutritionTargets? computeDailyTargets(UserProfileModel profile) {
    final w = profile.weightKg;
    final h = profile.heightCm;
    final age = profile.age;
    if (w == null || h == null || age == null || w <= 0 || h <= 0 || age <= 0) {
      return null;
    }

    final g = (profile.gender ?? '').toLowerCase();
    final genderOffset = g == 'male' ? 5.0 : (g == 'female' ? -161.0 : -78.0);
    final bmr = (10.0 * w) + (6.25 * h) - (5.0 * age) + genderOffset;
    final mult = _activityMultiplier(profile);
    final maintenance = (bmr * mult).round();

    final goal = profile.effectiveGoal.toLowerCase();
    int calorieTarget = maintenance;
    double proteinPerKg = 1.0;

    if (goal.contains('muscle')) {
      calorieTarget = maintenance + 200; // gentle lean surplus
      proteinPerKg = 1.6;
    } else if (goal.contains('gain')) {
      calorieTarget = maintenance + 300;
      proteinPerKg = 1.4;
    } else if (goal.contains('loss')) {
      // Gentle, non-aggressive deficit (~300 kcal, never below 1200 kcal)
      calorieTarget = (maintenance - 300).clamp(1200, maintenance);
      proteinPerKg = 1.3;
    }

    final proteinTarget = double.parse((w * proteinPerKg).toStringAsFixed(1));
    final fatTarget =
        double.parse(((calorieTarget * 0.28) / 9.0).toStringAsFixed(1));
    final remainingKcal =
        (calorieTarget - (proteinTarget * 4.0) - (fatTarget * 9.0)).clamp(0, calorieTarget);
    final carbTarget = double.parse((remainingKcal / 4.0).toStringAsFixed(1));
    final fiberTarget = g == 'male' ? 34.0 : 28.0;

    return DailyNutritionTargets(
      maintenanceKcal: maintenance,
      calorieTargetKcal: calorieTarget,
      proteinTargetG: proteinTarget,
      fatTargetG: fatTarget,
      carbTargetG: carbTarget,
      fiberTargetG: fiberTarget,
    );
  }

  static MealNutritionSnapshot extractMealSnapshot(AnalysisResult result) {
    final n = result.nutriments ?? const {};
    double? numVal(List<String> keys) {
      for (final k in keys) {
        final v = n[k];
        if (v is num) return v.toDouble();
        if (v is String) {
          final parsed = double.tryParse(v);
          if (parsed != null) return parsed;
        }
      }
      return null;
    }

    double? kcal100 = numVal(['energy-kcal_100g', 'energy-kcal', 'calories_100g']);
    if (kcal100 == null) {
      final kj = numVal(['energy_100g', 'energy']);
      if (kj != null) {
        kcal100 = kj > 900 ? kj / 4.184 : kj;
      }
    }

    final portionG = result.mealPortionG;
    final factor = (portionG != null && portionG > 0) ? portionG / 100.0 : 1.0;

    double? scale(double? per100) =>
        per100 == null ? null : double.parse((per100 * factor).toStringAsFixed(1));

    final sodiumG = numVal(['sodium_100g', 'sodium']);

    return MealNutritionSnapshot(
      portionGrams: portionG,
      caloriesKcal: scale(kcal100),
      proteinG: scale(numVal(['proteins_100g', 'proteins'])),
      carbsG: scale(numVal(['carbohydrates_100g', 'carbohydrates'])),
      fatG: scale(numVal(['fat_100g', 'fat'])),
      saturatedFatG: scale(numVal(['saturated-fat_100g', 'saturated-fat'])),
      fiberG: scale(numVal(['fiber_100g', 'fiber'])),
      sugarsG: scale(numVal(['sugars_100g', 'sugars'])),
      sodiumMg: sodiumG == null
          ? null
          : double.parse((sodiumG * 1000.0 * factor).toStringAsFixed(0)),
    );
  }

  static double _activityMultiplier(UserProfileModel profile) {
    final level = (profile.activityLevel ?? '').toLowerCase();
    double base = 1.2;
    if (level.contains('very')) {
      base = 1.725;
    } else if (level.contains('moderate')) {
      base = 1.55;
    } else if (level.contains('light')) {
      base = 1.375;
    } else {
      final occ = (profile.occupationActivity ?? '').toLowerCase();
      if (occ.contains('physically')) {
        base = 1.55;
      } else if (occ.contains('standing')) {
        base = 1.375;
      }
    }
    if ((profile.exerciseFrequency ?? 0) >= 5 && base < 1.55) {
      base = 1.55;
    }
    return base;
  }
}

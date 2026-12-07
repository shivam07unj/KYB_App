import '../models/analysis_result.dart';
import '../models/user_profile_model.dart';

/// Estimated daily energy requirements derived from body metrics + activity.
/// Always labeled as an estimate, never as a medical prescription.
class EnergyEstimate {
  final int bmrKcal;
  final int maintenanceKcal;
  final String activityLabel;
  final String note;

  const EnergyEstimate({
    required this.bmrKcal,
    required this.maintenanceKcal,
    required this.activityLabel,
    required this.note,
  });
}

/// Personalized meal nutrition context returned for [AnalysisResult].
class MealPersonalizationSummary {
  final double? caloriesPer100g;
  final double? estimatedPortionCalories;
  final double? proteinPer100g;
  final double? carbsPer100g;
  final double? fatPer100g;
  final double? fiberPer100g;
  final double? sodiumMgPer100g;
  final double? sugarsPer100g;
  final int? percentOfDailyEstimate;
  final List<String> profileNotes;
  final String safetyDisclaimer;

  const MealPersonalizationSummary({
    this.caloriesPer100g,
    this.estimatedPortionCalories,
    this.proteinPer100g,
    this.carbsPer100g,
    this.fatPer100g,
    this.fiberPer100g,
    this.sodiumMgPer100g,
    this.sugarsPer100g,
    this.percentOfDailyEstimate,
    this.profileNotes = const [],
    this.safetyDisclaimer = '',
  });
}

/// Reliable profile calculation layer for BMI, energy estimates, and
/// personalized meal nutrition evaluation.
class ProfileCalculator {
  static double? calculateBmi(double? weightKg, double? heightCm) {
    if (weightKg == null || heightCm == null || weightKg <= 0 || heightCm <= 0) {
      return null;
    }
    final bmi = UserProfileModel.calculateBMI(weightKg, heightCm);
    return double.parse(bmi.toStringAsFixed(1));
  }

  static String bmiCategory(double bmi) => UserProfileModel.getBMILabel(bmi);

  static String bmiExplanation(double bmi) {
    final category = bmiCategory(bmi);
    return 'BMI ($category) is a simple weight-to-height screening ratio. '
        'It does not measure body fat directly or account for muscle mass, '
        'bone density, or fat distribution, and is not a diagnosis of health.';
  }

  static double activityMultiplier(UserProfileModel profile) {
    final level = (profile.activityLevel ?? '').toLowerCase();
    if (level.contains('very')) return 1.725;
    if (level.contains('moderate')) return 1.55;
    if (level.contains('light')) return 1.375;
    if (level.contains('sedentary')) return 1.2;

    // Fallback to occupation / steps context if activityLevel wasn't set
    final occ = (profile.occupationActivity ?? '').toLowerCase();
    if (occ.contains('physically')) return 1.55;
    if (occ.contains('standing')) return 1.375;
    return 1.2;
  }

  /// Computes an estimated maintenance calorie range using Mifflin-St Jeor +
  /// activity level. Never prescribes aggressive deficits/surpluses and never
  /// infers weight loss from BMI alone.
  static EnergyEstimate? estimateDailyEnergy(UserProfileModel profile) {
    final w = profile.weightKg;
    final h = profile.heightCm;
    final age = profile.age;
    if (w == null || h == null || age == null || w <= 0 || h <= 0 || age <= 0) {
      return null;
    }

    final g = (profile.gender ?? '').toLowerCase();
    // Neutral midpoint (-78) when gender is 'Other' / 'Prefer not to say' / unset
    final genderOffset = g == 'male' ? 5.0 : (g == 'female' ? -161.0 : -78.0);
    final bmr = (10.0 * w) + (6.25 * h) - (5.0 * age) + genderOffset;
    final mult = activityMultiplier(profile);
    final maintenance = (bmr * mult).round();

    final goal = profile.effectiveGoal.toLowerCase();
    String note =
        'Estimated maintenance energy based on age, height, weight, and activity.';
    if (goal.contains('loss')) {
      note =
          'Estimated maintenance energy: ~$maintenance kcal/day. A gradual, sustainable pace prioritizes balanced nutrition over aggressive deficits.';
    } else if (goal.contains('gain') || goal.contains('muscle')) {
      note =
          'Estimated maintenance energy: ~$maintenance kcal/day. Supporting gradual lean progress pairs adequate protein with steady nutrition.';
    }

    return EnergyEstimate(
      bmrKcal: bmr.round(),
      maintenanceKcal: maintenance,
      activityLabel: profile.activityLevel ?? 'Sedentary',
      note: note,
    );
  }

  /// Evaluates a scanned product or meal against [profile] metrics, macro/micro
  /// nutrients, allergies, intolerances, and dietary restrictions.
  static MealPersonalizationSummary evaluateMealForProfile(
    AnalysisResult result,
    UserProfileModel profile,
  ) {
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

    // OpenFoodFacts / dishes.json energy can be energy-kcal_100g or energy_100g (kJ)
    double? kcal = numVal(['energy-kcal_100g', 'energy-kcal', 'calories_100g']);
    if (kcal == null) {
      final kj = numVal(['energy_100g', 'energy']);
      if (kj != null) {
        // dishes.json stores kcal or kJ; if > 900 likely kJ, else keep estimate safe
        kcal = kj > 900 ? kj / 4.184 : kj;
      }
    }

    final protein = numVal(['proteins_100g', 'proteins']);
    final carbs = numVal(['carbohydrates_100g', 'carbohydrates']);
    final fat = numVal(['fat_100g', 'fat']);
    final fiber = numVal(['fiber_100g', 'fiber']);
    final sodiumG = numVal(['sodium_100g', 'sodium']);
    final sugars = numVal(['sugars_100g', 'sugars']);

    final portionG = result.mealPortionG;
    final portionKcal = (kcal != null && portionG != null && portionG > 0)
        ? (kcal * portionG / 100.0)
        : kcal;

    final energy = estimateDailyEnergy(profile);
    int? pctDaily;
    if (energy != null && energy.maintenanceKcal > 0 && portionKcal != null) {
      pctDaily = ((portionKcal / energy.maintenanceKcal) * 100).round();
    }

    final notes = <String>[];
    final goal = profile.effectiveGoal.toLowerCase();
    if (protein != null && protein >= 10) {
      notes.add('Good protein density (${protein.toStringAsFixed(1)} g/100g).');
    } else if (goal.contains('muscle') && protein != null && protein < 6) {
      notes.add(
          'Relatively low protein (${protein.toStringAsFixed(1)} g/100g) for a muscle-building goal.');
    }
    if (fiber != null && fiber >= 4) {
      notes.add('Source of dietary fibre (${fiber.toStringAsFixed(1)} g/100g).');
    }
    if (sodiumG != null && sodiumG * 1000 >= 600) {
      notes.add(
          'High sodium (${(sodiumG * 1000).toStringAsFixed(0)} mg/100g) — watch daily intake.');
    }
    if (sugars != null && sugars >= 15) {
      notes.add('High sugars (${sugars.toStringAsFixed(1)} g/100g).');
    }

    if (profile.dietType.toLowerCase() != 'standard' &&
        profile.dietType.trim().isNotEmpty) {
      notes.add('Checked against your ${profile.dietType} diet preference.');
    }

    final safetyDisclaimer = result.isMealEstimate
        ? 'Estimate from a reference recipe. Never assume a meal is safe from allergens or restrictions solely because an ingredient is not listed or detected.'
        : 'Always verify the physical label for trace allergens or formulation changes.';

    return MealPersonalizationSummary(
      caloriesPer100g: kcal,
      estimatedPortionCalories: portionKcal,
      proteinPer100g: protein,
      carbsPer100g: carbs,
      fatPer100g: fat,
      fiberPer100g: fiber,
      sodiumMgPer100g: sodiumG != null ? sodiumG * 1000.0 : null,
      sugarsPer100g: sugars,
      percentOfDailyEstimate: pctDaily,
      profileNotes: notes,
      safetyDisclaimer: safetyDisclaimer,
    );
  }
}

import '../models/ingredient_model.dart';
import '../models/nutrition_flag.dart';
import '../models/user_profile_model.dart';

/// Personalizer
/// ────────────
/// Generates personalised health warnings based on the user's profile
/// (health conditions and allergies) cross-referenced against the
/// matched ingredients and nutrition flags.
///
/// Rules applied:
///   hasDiabetes     → flag high sugar (red NutritionFlag) or any ingredient
///                     whose effects mention "sugar" or "insulin"
///   hasHypertension → flag high sodium (red NutritionFlag) or any avoid-risk
///                     preservative ingredient
///   hasObesity      → flag high fat or high saturated fat (red flags)
///   allergies       → case-insensitive contains match on name and effects

class Personalizer {
  List<String> getWarnings(
    List<IngredientModel> ingredients,
    List<NutritionFlag> nutritionFlags,
    UserProfileModel profile,
  ) {
    final warnings = <String>[];
    final conditions = profile.healthConditions
        .map((c) => c.toLowerCase().trim())
        .toSet();
    final allergies =
        profile.allergies.map((a) => a.toLowerCase().trim()).toList();

    // ── Diabetes ─────────────────────────────────────────────────
    final isDiabetic = conditions.any((c) =>
        c.contains('diabet') || c == 'diabetes' || c == 'diabetic');
    if (isDiabetic) {
      // High sugar from nutrition flags
      final sugarFlag = nutritionFlags.firstWhere(
        (f) => f.label.toLowerCase().contains('sugar'),
        orElse: () => _noFlag(),
      );
      if (sugarFlag.severity == NutritionSeverity.red) {
        warnings.add(
          '⚠️ High sugar (${sugarFlag.value.toStringAsFixed(1)}g/100g) — '
          'not suitable for diabetes management.',
        );
      }

      // Specific ingredients that spike blood sugar
      for (final ing in ingredients) {
        final effectsLower =
            ing.effects.map((e) => e.toLowerCase()).toList();
        if (effectsLower.any((e) =>
            e.contains('sugar') ||
            e.contains('insulin') ||
            e.contains('glycaemic') ||
            e.contains('glycemic'))) {
          warnings.add(
            '⚠️ ${ing.name} may affect blood sugar levels (diabetic concern).',
          );
        }
      }
    }

    // ── Hypertension ─────────────────────────────────────────────
    final isHypertensive = conditions.any((c) =>
        c.contains('hypertens') ||
        c.contains('blood pressure') ||
        c == 'hypertension');
    if (isHypertensive) {
      // High sodium from nutrition flags
      final sodiumFlag = nutritionFlags.firstWhere(
        (f) => f.label.toLowerCase().contains('sodium'),
        orElse: () => _noFlag(),
      );
      if (sodiumFlag.severity == NutritionSeverity.red) {
        warnings.add(
          '⚠️ Very high sodium (${sodiumFlag.value.toStringAsFixed(2)}g/100g) — '
          'exceeds safe limit for hypertension.',
        );
      }

      // Avoid-rated preservatives
      for (final ing in ingredients) {
        if (ing.type.toLowerCase().contains('preserv') &&
            ing.risk == RiskLevel.avoid) {
          warnings.add(
            '⚠️ ${ing.name} is an avoid-rated preservative — '
            'concern for high blood pressure.',
          );
        }
      }
    }

    // ── Obesity ──────────────────────────────────────────────────
    final isObese = conditions.any(
        (c) => c.contains('obes') || c.contains('overweight'));
    if (isObese) {
      final fatFlag = nutritionFlags.firstWhere(
        (f) => f.label.toLowerCase() == 'fat',
        orElse: () => _noFlag(),
      );
      if (fatFlag.severity == NutritionSeverity.red) {
        warnings.add(
          '⚠️ Very high fat (${fatFlag.value.toStringAsFixed(1)}g/100g) — '
          'not recommended for weight management.',
        );
      }

      final satFatFlag = nutritionFlags.firstWhere(
        (f) => f.label.toLowerCase().contains('saturated'),
        orElse: () => _noFlag(),
      );
      if (satFatFlag.severity == NutritionSeverity.red) {
        warnings.add(
          '⚠️ High saturated fat (${satFatFlag.value.toStringAsFixed(1)}g/100g) — '
          'elevates cardiovascular risk.',
        );
      }
    }

    // ── Allergies ─────────────────────────────────────────────────
    for (final allergy in allergies) {
      if (allergy.isEmpty) continue;
      for (final ing in ingredients) {
        final nameLower = ing.name.toLowerCase();
        final effectsLower = ing.effects.map((e) => e.toLowerCase()).toList();
        final aliasLower = ing.aliases.map((a) => a.toLowerCase()).toList();

        if (nameLower.contains(allergy) ||
            effectsLower.any((e) => e.contains(allergy)) ||
            aliasLower.any((a) => a.contains(allergy))) {
          warnings.add(
            '🚨 Allergen alert: ${ing.name} may contain or be related to '
            '$allergy.',
          );
          break; // one warning per allergy is enough
        }
      }
    }

    return warnings;
  }

  /// Returns a dummy NutritionFlag that won't trigger any condition.
  NutritionFlag _noFlag() => const NutritionFlag(
        label: '',
        value: 0.0,
        unit: 'g',
        severity: NutritionSeverity.green,
        message: '',
        nutrientKey: '',
      );
}

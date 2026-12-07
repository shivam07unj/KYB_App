import '../models/ingredient_model.dart';
import '../models/nutrition_flag.dart';
import '../models/personal_warning.dart';
import '../models/user_profile_model.dart';
import '../models/verdict.dart';
import 'allergen_detector.dart';

/// Combined result of personalisation + final [Verdict] evaluation.
class PersonalizationVerdictResult {
  final Verdict verdict;
  final List<String> verdictReasons;
  final List<PersonalWarning> warnings;
  final bool isPersonal;

  const PersonalizationVerdictResult({
    required this.verdict,
    required this.verdictReasons,
    required this.warnings,
    required this.isPersonal,
  });
}

/// Personalizer
/// ────────────
/// Generates structured [PersonalWarning] items and resolves the final
/// [Verdict] (`safe`, `caution`, `avoid`) + `verdictReasons`.
///
/// NEVER reads free-text `IngredientModel.effects` for any decision.
class Personalizer {
  final AllergenDetector _allergenDetector = AllergenDetector();

  /// Resolves the final [Verdict] and `verdictReasons` applying Rules 1 → 2 → 3
  /// in order:
  ///   1. AVOID if: (a) declared user allergen detected; (b) condition-specific
  ///      red flag (or high strictness >= 75 on relevant yellow flag);
  ///      (c) quality score < 40.
  ///   2. CAUTION if: quality score 40–69; condition-relevant yellow flag;
  ///      allergen in "may contain" / "traces"; no ingredients matched;
  ///      or condition proxy firing without nutrition data.
  ///   3. SAFE otherwise.
  ///
  /// When `!profile.hasPersonalData`, returns ONLY a General verdict based on
  /// quality score and general nutrition flags (never profile reasons).
  PersonalizationVerdictResult resolveVerdict({
    required int qualityScore,
    required List<IngredientModel> ingredients,
    required List<NutritionFlag> nutritionFlags,
    required UserProfileModel profile,
    String rawText = '',
    AllergenDetectionResult? allergenResult,
    bool? nutritionAvailable,
  }) {
    final hasNutrition = nutritionAvailable ?? nutritionFlags.isNotEmpty;

    if (!profile.hasPersonalData) {
      return _resolveGeneralVerdict(
        qualityScore: qualityScore,
        ingredients: ingredients,
        nutritionFlags: nutritionFlags,
        hasNutrition: hasNutrition,
      );
    }

    final warnings = evaluate(
      ingredients: ingredients,
      nutritionFlags: nutritionFlags,
      profile: profile,
      rawText: rawText,
      allergenResult: allergenResult,
      nutritionAvailable: hasNutrition,
    );

    final conditions = profile.healthConditions
        .map((c) => c.toLowerCase().trim())
        .where((c) => c.isNotEmpty)
        .toSet();
    final allergies = profile.allergies
        .map((a) => a.toLowerCase().trim())
        .where((a) => a.isNotEmpty)
        .toList();

    final detectedAllergens =
        allergenResult ?? _allergenDetector.detectDetailed(ingredients, rawText);
    final highStrictness = profile.strictness >= 75;

    final avoidReasons = <String>[];
    final cautionReasons = <String>[];

    // ── Rule 1(a): Declared allergens in `contains` ──────────────
    final handledGroups = <String>{};
    for (final allergy in allergies) {
      final group = AllergenDetector.resolveGroup(allergy);
      if (group != null) {
        if (!handledGroups.add(group)) continue;
        if (detectedAllergens.contains.contains(group)) {
          final src = detectedAllergens.containsSources[group] ?? group;
          avoidReasons.add(
            'Contains $group ($src): you listed a $allergy allergy',
          );
        } else if (detectedAllergens.mayContain.contains(group)) {
          final src = detectedAllergens.mayContainSources[group] ?? group;
          cautionReasons.add(
            'May contain traces of $group ($src): you listed a $allergy allergy',
          );
        }
      } else {
        final custom = _allergenDetector.detectCustomAllergy(
          allergy,
          ingredients,
          rawText,
        );
        if (custom.inContains) {
          avoidReasons.add(
            'Contains $allergy (${custom.source}): you listed a $allergy allergy',
          );
        } else if (custom.inMayContain) {
          cautionReasons.add(
            'May contain traces of $allergy (${custom.source}): you listed a $allergy allergy',
          );
        }
      }
    }

    // Gluten allergy condition -> gluten/wheat group
    if (conditions.any(
      (c) =>
          c.contains('gluten') ||
          c.contains('celiac') ||
          c.contains('coeliac'),
    )) {
      if (detectedAllergens.contains.contains('gluten/wheat')) {
        final src =
            detectedAllergens.containsSources['gluten/wheat'] ?? 'gluten';
        avoidReasons.add(
          'Contains gluten/wheat ($src): you have a gluten allergy',
        );
      } else if (detectedAllergens.mayContain.contains('gluten/wheat')) {
        final src =
            detectedAllergens.mayContainSources['gluten/wheat'] ?? 'gluten';
        cautionReasons.add(
          'May contain traces of gluten/wheat ($src): you have a gluten allergy',
        );
      }
    }

    // Lactose intolerance condition -> milk group (Caution unless milk allergy already listed)
    if (conditions.any((c) => c.contains('lactose')) &&
        !handledGroups.contains('milk')) {
      if (detectedAllergens.contains.contains('milk')) {
        final src = detectedAllergens.containsSources['milk'] ?? 'milk';
        cautionReasons.add(
          'Contains milk ($src): you have lactose intolerance',
        );
      } else if (detectedAllergens.mayContain.contains('milk')) {
        final src = detectedAllergens.mayContainSources['milk'] ?? 'milk';
        cautionReasons.add(
          'May contain traces of milk ($src): you have lactose intolerance',
        );
      }
    }

    // ── Rule 1(b) & Rule 2: Condition-specific red/yellow flags ──
    if (hasNutrition) {
      void checkFlag({
        required String nutrientKey,
        required String displayName,
        required String conditionText,
        bool isSodiumMg = false,
      }) {
        final flag = _findFlag(nutritionFlags, nutrientKey: nutrientKey);
        if (flag == null) return;
        final amount = isSodiumMg
            ? '${(flag.value * 1000).toStringAsFixed(0)} mg/100 g'
            : '${_fmt(flag.value)} g/100 g';
        if (flag.severity == NutritionSeverity.red) {
          avoidReasons.add('$displayName $amount is high: $conditionText');
        } else if (flag.severity == NutritionSeverity.yellow) {
          if (highStrictness) {
            avoidReasons.add(
              '$displayName $amount is moderate (high strictness): $conditionText',
            );
          } else {
            cautionReasons.add(
              '$displayName $amount is moderate: $conditionText',
            );
          }
        }
      }

      if (conditions.any((c) => c.contains('diabet'))) {
        checkFlag(
          nutrientKey: 'sugars_100g',
          displayName: 'Sugar',
          conditionText: 'you have diabetes',
        );
      }
      if (conditions.any(
          (c) => c.contains('hypertens') || c.contains('blood pressure'))) {
        checkFlag(
          nutrientKey: 'sodium_100g',
          displayName: 'Sodium',
          conditionText: 'you have hypertension',
          isSodiumMg: true,
        );
      }
      if (conditions.any((c) => c.contains('heart'))) {
        checkFlag(
          nutrientKey: 'sodium_100g',
          displayName: 'Sodium',
          conditionText: 'you have heart disease',
          isSodiumMg: true,
        );
        checkFlag(
          nutrientKey: 'saturated-fat_100g',
          displayName: 'Saturated fat',
          conditionText: 'you have heart disease',
        );
      }
      if (conditions
          .any((c) => c.contains('obes') || c.contains('overweight'))) {
        checkFlag(
          nutrientKey: 'fat_100g',
          displayName: 'Fat',
          conditionText: 'you selected weight management',
        );
        checkFlag(
          nutrientKey: 'saturated-fat_100g',
          displayName: 'Saturated fat',
          conditionText: 'you selected weight management',
        );
      }
    } else {
      // Nutrition unavailable: condition proxies prevent Safe verdict (Caution, or Avoid if high strictness on top-3)
      for (final w in warnings) {
        if (w.type == PersonalWarningType.condition &&
            w.estimatedFromIngredients) {
          if (highStrictness && w.severity == WarningSeverity.avoid) {
            avoidReasons.add('${w.target}: ${w.reason}');
          } else {
            cautionReasons.add('${w.target}: ${w.reason}');
          }
        }
      }
    }

    // ── Rule 1(c): Quality score < 40 ────────────────────────────
    if (qualityScore < 40) {
      avoidReasons.add('Product Quality is $qualityScore/100 (below 40)');
    } else if (qualityScore < 70) {
      cautionReasons
          .add('Product Quality is $qualityScore/100 (between 40 and 69)');
    }

    // ── Rule 2: No matched ingredients ("insufficient data") ─────
    if (ingredients.isEmpty) {
      cautionReasons.add(
        'Insufficient data — no ingredients could be matched',
      );
    }

    // ── Final Verdict precedence: AVOID -> CAUTION -> SAFE ───────
    final Verdict verdict;
    final List<String> reasons;
    if (avoidReasons.isNotEmpty) {
      verdict = Verdict.avoid;
      reasons = _dedupeStrings([...avoidReasons, ...cautionReasons]);
    } else if (cautionReasons.isNotEmpty) {
      verdict = Verdict.caution;
      reasons = _dedupeStrings(cautionReasons);
    } else {
      verdict = Verdict.safe;
      reasons = [
        'Product Quality is $qualityScore/100 with no relevant condition or allergen flags',
      ];
    }

    return PersonalizationVerdictResult(
      verdict: verdict,
      verdictReasons: reasons,
      warnings: warnings,
      isPersonal: true,
    );
  }

  PersonalizationVerdictResult _resolveGeneralVerdict({
    required int qualityScore,
    required List<IngredientModel> ingredients,
    required List<NutritionFlag> nutritionFlags,
    required bool hasNutrition,
  }) {
    final reasons = <String>[];

    if (qualityScore < 40) {
      reasons.add('Product Quality is $qualityScore/100 (below 40)');
    } else if (qualityScore < 70) {
      reasons.add('Product Quality is $qualityScore/100 (between 40 and 69)');
    } else {
      reasons.add('Product Quality is $qualityScore/100');
    }

    if (ingredients.isEmpty) {
      reasons.add('Insufficient data — no ingredients could be matched');
    }

    if (hasNutrition) {
      for (final f in nutritionFlags) {
        if (f.severity == NutritionSeverity.red) {
          final amt = f.nutrientKey == 'sodium_100g'
              ? '${(f.value * 1000).toStringAsFixed(0)} mg/100 g'
              : '${_fmt(f.value)} g/100 g';
          reasons.add('${f.label} $amt is high');
        }
      }
    }

    final Verdict verdict;
    if (qualityScore < 40) {
      verdict = Verdict.avoid;
    } else if (qualityScore < 70 || ingredients.isEmpty) {
      verdict = Verdict.caution;
    } else {
      verdict = Verdict.safe;
    }

    return PersonalizationVerdictResult(
      verdict: verdict,
      verdictReasons: _dedupeStrings(reasons),
      warnings: const [],
      isPersonal: false,
    );
  }

  /// Structured evaluation returning `{type, severity, target, reason}`.
  List<PersonalWarning> evaluate({
    required List<IngredientModel> ingredients,
    required List<NutritionFlag> nutritionFlags,
    required UserProfileModel profile,
    String rawText = '',
    AllergenDetectionResult? allergenResult,
    bool? nutritionAvailable,
  }) {
    if (!profile.hasPersonalData) return const [];

    final hasNutrition = nutritionAvailable ?? nutritionFlags.isNotEmpty;
    final highStrictness = profile.strictness >= 75;
    final warnings = <PersonalWarning>[];
    final conditions = profile.healthConditions
        .map((c) => c.toLowerCase().trim())
        .where((c) => c.isNotEmpty)
        .toSet();
    final allergies = profile.allergies
        .map((a) => a.toLowerCase().trim())
        .where((a) => a.isNotEmpty)
        .toList();

    final detectedAllergens =
        allergenResult ?? _allergenDetector.detectDetailed(ingredients, rawText);

    final userAllergyGroups = <String>{
      for (final a in allergies)
        if (AllergenDetector.resolveGroup(a) != null)
          AllergenDetector.resolveGroup(a)!,
    };

    // ── Condition: Diabetes ──────────────────────────────────────
    if (conditions.any((c) => c.contains('diabet'))) {
      if (hasNutrition) {
        final sugarFlag =
            _findFlag(nutritionFlags, nutrientKey: 'sugars_100g');
        if (sugarFlag != null &&
            (sugarFlag.severity == NutritionSeverity.red ||
                (highStrictness &&
                    sugarFlag.severity == NutritionSeverity.yellow))) {
          warnings.add(PersonalWarning(
            type: PersonalWarningType.condition,
            severity: WarningSeverity.avoid,
            target: 'Sugar (${sugarFlag.value.toStringAsFixed(1)}g/100g)',
            reason:
                'Sugar ${sugarFlag.value.toStringAsFixed(1)} g/100 g is ${sugarFlag.severity == NutritionSeverity.red ? "high" : "moderate (strict)"}: you have diabetes.',
          ));
        }
      }

      for (final match in _taggedWithPosition(ingredients, 'sugar_source')) {
        warnings.add(_buildConditionProxyWarning(
          ing: match.ingredient,
          index: match.index,
          hasNutrition: hasNutrition,
          nutrientWord: 'sugar',
          conditionLabel: 'diabetes',
        ));
      }
    }

    // ── Condition: Hypertension ──────────────────────────────────
    if (conditions
        .any((c) => c.contains('hypertens') || c.contains('blood pressure'))) {
      if (hasNutrition) {
        final sodiumFlag =
            _findFlag(nutritionFlags, nutrientKey: 'sodium_100g');
        if (sodiumFlag != null &&
            (sodiumFlag.severity == NutritionSeverity.red ||
                (highStrictness &&
                    sodiumFlag.severity == NutritionSeverity.yellow))) {
          warnings.add(PersonalWarning(
            type: PersonalWarningType.condition,
            severity: WarningSeverity.avoid,
            target:
                'Sodium (${(sodiumFlag.value * 1000).toStringAsFixed(0)}mg/100g)',
            reason:
                'Sodium ${(sodiumFlag.value * 1000).toStringAsFixed(0)} mg/100 g is ${sodiumFlag.severity == NutritionSeverity.red ? "high" : "moderate (strict)"}: you have hypertension.',
          ));
        }
      }

      for (final match in _taggedWithPosition(ingredients, 'sodium_source')) {
        warnings.add(_buildConditionProxyWarning(
          ing: match.ingredient,
          index: match.index,
          hasNutrition: hasNutrition,
          nutrientWord: 'sodium',
          conditionLabel: 'hypertension',
        ));
      }
    }

    // ── Condition: Heart Disease ─────────────────────────────────
    if (conditions.any((c) => c.contains('heart'))) {
      if (hasNutrition) {
        final sodiumFlag =
            _findFlag(nutritionFlags, nutrientKey: 'sodium_100g');
        if (sodiumFlag != null &&
            (sodiumFlag.severity == NutritionSeverity.red ||
                (highStrictness &&
                    sodiumFlag.severity == NutritionSeverity.yellow))) {
          warnings.add(PersonalWarning(
            type: PersonalWarningType.condition,
            severity: WarningSeverity.avoid,
            target:
                'Sodium (${(sodiumFlag.value * 1000).toStringAsFixed(0)}mg/100g)',
            reason:
                'Sodium ${(sodiumFlag.value * 1000).toStringAsFixed(0)} mg/100 g is high: you have heart disease.',
          ));
        }

        final satFatFlag =
            _findFlag(nutritionFlags, nutrientKey: 'saturated-fat_100g');
        if (satFatFlag != null &&
            (satFatFlag.severity == NutritionSeverity.red ||
                (highStrictness &&
                    satFatFlag.severity == NutritionSeverity.yellow))) {
          warnings.add(PersonalWarning(
            type: PersonalWarningType.condition,
            severity: WarningSeverity.avoid,
            target:
                'Saturated Fat (${satFatFlag.value.toStringAsFixed(1)}g/100g)',
            reason:
                'Saturated fat ${satFatFlag.value.toStringAsFixed(1)} g/100 g is high: you have heart disease.',
          ));
        }
      }

      for (final match in _taggedWithPosition(ingredients, 'sodium_source')) {
        warnings.add(_buildConditionProxyWarning(
          ing: match.ingredient,
          index: match.index,
          hasNutrition: hasNutrition,
          nutrientWord: 'sodium',
          conditionLabel: 'heart disease',
        ));
      }

      for (final match in _taggedWithPosition(ingredients, 'fat_source')) {
        warnings.add(_buildConditionProxyWarning(
          ing: match.ingredient,
          index: match.index,
          hasNutrition: hasNutrition,
          nutrientWord: 'saturated/trans fat',
          conditionLabel: 'heart disease',
        ));
      }
    }

    // ── Condition: Obesity ───────────────────────────────────────
    if (conditions.any((c) => c.contains('obes') || c.contains('overweight'))) {
      if (hasNutrition) {
        for (final key
            in const ['fat_100g', 'saturated-fat_100g', 'sugars_100g']) {
          final flag = _findFlag(nutritionFlags, nutrientKey: key);
          if (flag != null &&
              (flag.severity == NutritionSeverity.red ||
                  (highStrictness &&
                      flag.severity == NutritionSeverity.yellow))) {
            warnings.add(PersonalWarning(
              type: PersonalWarningType.condition,
              severity: WarningSeverity.avoid,
              target: '${flag.label} (${flag.value.toStringAsFixed(1)}g/100g)',
              reason:
                  '${flag.label} ${flag.value.toStringAsFixed(1)} g/100 g is high: you selected weight management.',
            ));
          }
        }
      }

      for (var i = 0; i < ingredients.length; i++) {
        final ing = ingredients[i];
        final isFat = ing.tags.contains('fat_source');
        final isSugar = ing.tags.contains('sugar_source');
        if (!isFat && !isSugar) continue;
        warnings.add(_buildConditionProxyWarning(
          ing: ing,
          index: i,
          hasNutrition: hasNutrition,
          nutrientWord: isFat ? 'calorie-dense fat' : 'added sugar',
          conditionLabel: 'weight management',
        ));
      }
    }

    // ── Condition: Lactose Intolerance ───────────────────────────
    if (conditions.any((c) => c.contains('lactose'))) {
      final hasMilkAllergy = userAllergyGroups.contains('milk');
      if (detectedAllergens.contains.contains('milk')) {
        final src = detectedAllergens.containsSources['milk'] ?? 'milk';
        warnings.add(PersonalWarning(
          type: PersonalWarningType.condition,
          severity: hasMilkAllergy
              ? WarningSeverity.avoid
              : WarningSeverity.caution,
          target: src,
          reason: 'Contains dairy/lactose ($src).',
        ));
      } else if (detectedAllergens.mayContain.contains('milk')) {
        final src = detectedAllergens.mayContainSources['milk'] ?? 'milk';
        warnings.add(PersonalWarning(
          type: PersonalWarningType.condition,
          severity: WarningSeverity.caution,
          target: src,
          reason: 'May contain traces of dairy/lactose ($src).',
        ));
      }
    }

    // ── Condition: Gluten Allergy ────────────────────────────────
    if (conditions.any(
      (c) =>
          c.contains('gluten') ||
          c.contains('celiac') ||
          c.contains('coeliac'),
    )) {
      if (detectedAllergens.contains.contains('gluten/wheat')) {
        final src =
            detectedAllergens.containsSources['gluten/wheat'] ?? 'gluten';
        warnings.add(PersonalWarning(
          type: PersonalWarningType.condition,
          severity: WarningSeverity.avoid,
          target: src,
          reason: 'Contains gluten/wheat ($src) — avoid for gluten allergy.',
        ));
      } else if (detectedAllergens.mayContain.contains('gluten/wheat')) {
        final src =
            detectedAllergens.mayContainSources['gluten/wheat'] ?? 'gluten';
        warnings.add(PersonalWarning(
          type: PersonalWarningType.condition,
          severity: WarningSeverity.caution,
          target: src,
          reason: 'May contain traces of gluten/wheat ($src).',
        ));
      }
    }

    // ── Allergies ────────────────────────────────────────────────
    final handledGroups = <String>{};
    for (final allergy in allergies) {
      final group = AllergenDetector.resolveGroup(allergy);
      if (group != null) {
        if (!handledGroups.add(group)) continue;
        if (detectedAllergens.contains.contains(group)) {
          final src = detectedAllergens.containsSources[group] ?? group;
          warnings.add(PersonalWarning(
            type: PersonalWarningType.allergen,
            severity: WarningSeverity.avoid,
            target: src,
            reason: 'Contains $group ($src): you listed a $allergy allergy.',
          ));
        } else if (detectedAllergens.mayContain.contains(group)) {
          final src = detectedAllergens.mayContainSources[group] ?? group;
          warnings.add(PersonalWarning(
            type: PersonalWarningType.allergen,
            severity: WarningSeverity.caution,
            target: src,
            reason:
                'May contain traces of $group ($src): you listed a $allergy allergy.',
          ));
        }
      } else {
        final custom = _allergenDetector.detectCustomAllergy(
          allergy,
          ingredients,
          rawText,
        );
        if (custom.inContains) {
          warnings.add(PersonalWarning(
            type: PersonalWarningType.allergen,
            severity: WarningSeverity.avoid,
            target: custom.source,
            reason:
                'Contains $allergy (${custom.source}): you listed a $allergy allergy.',
          ));
        } else if (custom.inMayContain) {
          warnings.add(PersonalWarning(
            type: PersonalWarningType.allergen,
            severity: WarningSeverity.caution,
            target: custom.source,
            reason:
                'May contain traces of $allergy (${custom.source}): you listed a $allergy allergy.',
          ));
        }
      }
    }

    return _dedupe(warnings);
  }

  /// Formatted string list wrapper for UI display and legacy callers.
  List<String> getWarnings(
    List<IngredientModel> ingredients,
    List<NutritionFlag> nutritionFlags,
    UserProfileModel profile, {
    String rawText = '',
    bool? nutritionAvailable,
  }) {
    return evaluate(
      ingredients: ingredients,
      nutritionFlags: nutritionFlags,
      profile: profile,
      rawText: rawText,
      nutritionAvailable: nutritionAvailable,
    ).map((w) => w.formatted).toList();
  }

  PersonalWarning _buildConditionProxyWarning({
    required IngredientModel ing,
    required int index,
    required bool hasNutrition,
    required String nutrientWord,
    required String conditionLabel,
  }) {
    if (hasNutrition) {
      return PersonalWarning(
        type: PersonalWarningType.condition,
        severity: ing.risk == RiskLevel.avoid
            ? WarningSeverity.avoid
            : WarningSeverity.caution,
        target: ing.name,
        reason:
            '${ing.name} is a $nutrientWord source — limit for $conditionLabel.',
        estimatedFromIngredients: false,
      );
    }

    final isTop3 = index < 3;
    return PersonalWarning(
      type: PersonalWarningType.condition,
      severity: isTop3 ? WarningSeverity.avoid : WarningSeverity.caution,
      target: ing.name,
      reason: isTop3
          ? 'Top-${index + 1} ingredient is a $nutrientWord source for $conditionLabel (estimated from ingredients).'
          : 'Ingredient #${index + 1} is a $nutrientWord source for $conditionLabel (estimated from ingredients).',
      estimatedFromIngredients: true,
    );
  }

  NutritionFlag? _findFlag(
    List<NutritionFlag> flags, {
    required String nutrientKey,
  }) {
    for (final f in flags) {
      if (f.nutrientKey == nutrientKey) {
        return f;
      }
    }
    return null;
  }

  Iterable<({IngredientModel ingredient, int index})> _taggedWithPosition(
    List<IngredientModel> ingredients,
    String tag,
  ) sync* {
    for (var i = 0; i < ingredients.length; i++) {
      if (ingredients[i].tags.contains(tag)) {
        yield (ingredient: ingredients[i], index: i);
      }
    }
  }

  String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  List<PersonalWarning> _dedupe(List<PersonalWarning> input) {
    final seen = <PersonalWarning>{};
    final out = <PersonalWarning>[];
    for (final w in input) {
      if (seen.add(w)) out.add(w);
    }
    return out;
  }

  List<String> _dedupeStrings(List<String> input) {
    final seen = <String>{};
    final out = <String>[];
    for (final s in input) {
      if (seen.add(s)) out.add(s);
    }
    return out;
  }
}

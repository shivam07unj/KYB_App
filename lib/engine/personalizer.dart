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
    final warnings = evaluate(
      ingredients: ingredients,
      nutritionFlags: nutritionFlags,
      profile: profile,
      rawText: rawText,
      allergenResult: allergenResult,
      nutritionAvailable: hasNutrition,
    );
    final general = !profile.hasPersonalData;
    final scoreReason = qualityScore < 40
        ? 'Product Quality is $qualityScore/100 (below 40)'
        : qualityScore < 70
            ? 'Product Quality is $qualityScore/100 (between 40 and 69)'
            : 'Product Quality is $qualityScore/100';
    final reasons = <String>[
      ...warnings.map((w) => w.displayReason),
      if (qualityScore < 70 || (general && qualityScore < 80)) scoreReason,
    ];
    final hasMeasuredAvoid = warnings.any((w) =>
        w.severity == WarningSeverity.avoid && w.measured);
    final hasCaution = warnings.any((w) => w.severity == WarningSeverity.caution) ||
        ingredients.isEmpty || qualityScore < 70 ||
        (general && !hasNutrition && warnings.any((w) => !w.measured));
    final verdict = hasMeasuredAvoid || qualityScore < 40
        ? Verdict.avoid
        : hasCaution
            ? Verdict.caution
            : Verdict.safe;

    return PersonalizationVerdictResult(
      verdict: verdict,
      verdictReasons: reasons,
      warnings: warnings,
      isPersonal: !general,
    );
  }

  /// Structured evaluation returning `{type, severity, target, reason, measured}`.
  List<PersonalWarning> evaluate({
    required List<IngredientModel> ingredients,
    required List<NutritionFlag> nutritionFlags,
    required UserProfileModel profile,
    String rawText = '',
    AllergenDetectionResult? allergenResult,
    bool? nutritionAvailable,
  }) {
    final hasNutrition = nutritionAvailable ?? nutritionFlags.isNotEmpty;
    final highStrictness = profile.strictness >= 75;
    final warnings = <PersonalWarning>[];
    final general = !profile.hasPersonalData;
    if (ingredients.isEmpty) {
      warnings.add(const PersonalWarning(
        type: PersonalWarningType.condition,
        severity: WarningSeverity.caution,
        target: 'Ingredients',
        reason: 'Insufficient data — no ingredients could be matched',
        measured: false,
        conditions: ['general'],
      ));
    }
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

    void addMeasured(NutritionFlag? flag, String condition, {bool sodiumMg = false}) {
      if (flag == null || flag.severity == NutritionSeverity.green) return;
      final amount = sodiumMg
          ? '${(flag.value * 1000).toStringAsFixed(0)} mg/100 g'
          : '${_fmt(flag.value)} g/100 g';
      final severe = flag.severity == NutritionSeverity.red || highStrictness;
      warnings.add(PersonalWarning(
        type: PersonalWarningType.condition,
        severity: severe ? WarningSeverity.avoid : WarningSeverity.caution,
        target: flag.label,
        reason: '${flag.label} $amount is ${flag.severity == NutritionSeverity.red ? 'high' : 'moderate'}',
        measured: true,
        conditions: [condition],
      ));
    }
    // ── Condition: Diabetes ──────────────────────────────────────
    // ── Condition: Hypertension ──────────────────────────────────
    // ── Condition: Heart Disease ─────────────────────────────────
    // ── Condition: Obesity ───────────────────────────────────────
    if (hasNutrition) {
      if (conditions.any((c) => c.contains('diabet'))) addMeasured(_findFlag(nutritionFlags, nutrientKey: 'sugars_100g'), 'diabetes');
      if (conditions.any((c) => c.contains('hypertens') || c.contains('blood pressure'))) addMeasured(_findFlag(nutritionFlags, nutrientKey: 'sodium_100g'), 'hypertension', sodiumMg: true);
      if (conditions.any((c) => c.contains('heart'))) {
        addMeasured(_findFlag(nutritionFlags, nutrientKey: 'sodium_100g'), 'heart disease', sodiumMg: true);
        addMeasured(_findFlag(nutritionFlags, nutrientKey: 'saturated-fat_100g'), 'heart disease');
      }
      if (conditions.any((c) => c.contains('obes') || c.contains('overweight'))) {
        for (final key in const ['fat_100g', 'saturated-fat_100g', 'sugars_100g']) {
          addMeasured(_findFlag(nutritionFlags, nutrientKey: key), 'obesity');
        }
      }
    } else {
      final conditionDefs = <({String tag, String condition, String word, int limit})>[
        if (conditions.any((c) => c.contains('diabet')))
          (tag: 'sugar_source', condition: 'diabetes', word: 'an added sugar', limit: 3),
        if (conditions.any((c) => c.contains('hypertens') || c.contains('blood pressure')))
          (tag: 'sodium_source', condition: 'hypertension', word: 'a sodium', limit: 5),
        if (conditions.any((c) => c.contains('heart')))
          (tag: 'sodium_source', condition: 'heart disease', word: 'a sodium', limit: 5),
        if (conditions.any((c) => c.contains('heart')))
          (tag: 'fat_source', condition: 'heart disease', word: 'a fat', limit: 5),
        if (conditions.any((c) => c.contains('obes') || c.contains('overweight')))
          (tag: 'fat_source', condition: 'obesity', word: 'a calorie-dense fat', limit: 5),
        if (conditions.any((c) => c.contains('obes') || c.contains('overweight')))
          (tag: 'sugar_source', condition: 'obesity', word: 'an added sugar', limit: 3),
      ];
      for (final def in conditionDefs) {
        for (final match in _taggedWithPosition(ingredients, def.tag).where((m) => m.index < def.limit)) {
          warnings.add(_buildConditionProxyWarning(
            ing: match.ingredient,
            index: match.index,
            hasNutrition: false,
            nutrientWord: def.word,
            conditionLabel: def.condition,
          ));
        }
      }
    }

    if (general && !hasNutrition) {
      for (final match in _taggedWithPosition(ingredients, 'sugar_source').where((m) => m.index < 3)) {
        if (!warnings.any((w) => w.target == match.ingredient.name && !w.measured)) warnings.add(_buildGeneralProxyWarning(match.ingredient, 'sugar source'));
      }
      final seenFat = <String>{};
      for (final match in _taggedWithPosition(ingredients, 'fat_source').where((m) => m.index < 5)) {
        if (!seenFat.add(match.ingredient.id)) continue;
        final name = match.ingredient.name.toLowerCase();
        final cause = name.contains('palm oil')
            ? 'palm oil'
            : (name.contains('hydrogenated') || name.contains('butter'))
                ? 'fat source'
                : null;
        if (cause != null) warnings.add(_buildGeneralProxyWarning(match.ingredient, cause));
      }
      for (final match in _taggedWithPosition(ingredients, 'sodium_source').where((m) => m.index < 5)) {
        if (!warnings.any((w) => w.target == match.ingredient.name && !w.measured)) {
          warnings.add(_buildGeneralProxyWarning(match.ingredient, 'sodium source'));
        }
      }
      final additives = ingredients.where(_isAdditiveClass).toList();
      if (additives.length >= 3) {
        warnings.add(PersonalWarning(
          type: PersonalWarningType.condition,
          severity: WarningSeverity.caution,
          target: 'Additives',
          reason: 'Estimated from ingredients: 3 or more additive-class ingredients',
          estimatedFromIngredients: true,
          measured: false,
        ));
      }
    }

    // ── Condition: Lactose Intolerance ───────────────────────────
    if (conditions.any((c) => c.contains('lactose'))) {
      if (detectedAllergens.contains.contains('milk')) {
        final src = detectedAllergens.containsSources['milk'] ?? 'milk';
        warnings.add(PersonalWarning(
          type: PersonalWarningType.allergen,
          severity: WarningSeverity.caution,
          target: src,
          reason: 'Contains dairy/lactose ($src).',
          measured: true,
          conditions: const ['lactose intolerance'],
        ));
      } else if (detectedAllergens.mayContain.contains('milk')) {
        final src = detectedAllergens.mayContainSources['milk'] ?? 'milk';
        warnings.add(PersonalWarning(
          type: PersonalWarningType.allergen,
          severity: WarningSeverity.caution,
          target: src,
          reason: 'May contain traces of dairy/lactose ($src).',
          measured: true,
          conditions: const ['lactose intolerance'],
        ));
      }
    }

    // Milk warnings are grouped after detection so allergy and intolerance
    // share one cause with the combined condition list.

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
          type: PersonalWarningType.allergen,
          severity: WarningSeverity.avoid,
          target: src,
          reason: 'Contains gluten/wheat ($src) — avoid for gluten allergy.',
          conditions: const ['gluten allergy'],
        ));
      } else if (detectedAllergens.mayContain.contains('gluten/wheat')) {
        final src =
            detectedAllergens.mayContainSources['gluten/wheat'] ?? 'gluten';
        warnings.add(PersonalWarning(
          type: PersonalWarningType.allergen,
          severity: WarningSeverity.caution,
          target: src,
          reason: 'May contain traces of gluten/wheat ($src).',
          conditions: const ['gluten allergy'],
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
            conditions: ['$allergy allergy'],
          ));
        } else if (detectedAllergens.mayContain.contains(group)) {
          final src = detectedAllergens.mayContainSources[group] ?? group;
          warnings.add(PersonalWarning(
            type: PersonalWarningType.allergen,
            severity: WarningSeverity.caution,
            target: src,
            reason:
                'May contain traces of $group ($src): you listed a $allergy allergy.',
            conditions: ['$allergy allergy'],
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
            conditions: ['$allergy allergy'],
          ));
        } else if (custom.inMayContain) {
          warnings.add(PersonalWarning(
            type: PersonalWarningType.allergen,
            severity: WarningSeverity.caution,
            target: custom.source,
            reason:
                'May contain traces of $allergy (${custom.source}): you listed a $allergy allergy.',
            conditions: ['$allergy allergy'],
          ));
        }
      }
    }

    // ── Food Intolerances ────────────────────────────────────────
    final intolerances = profile.foodIntolerances
        .map((i) => i.toLowerCase().trim())
        .where((i) => i.isNotEmpty)
        .toList();
    for (final intol in intolerances) {
      final group = AllergenDetector.resolveGroup(intol);
      if (group != null) {
        if (detectedAllergens.contains.contains(group)) {
          final src = detectedAllergens.containsSources[group] ?? group;
          warnings.add(PersonalWarning(
            type: PersonalWarningType.condition,
            severity: highStrictness ? WarningSeverity.avoid : WarningSeverity.caution,
            target: src,
            reason:
                'Contains $group ($src): listed in your food intolerances ($intol).',
            measured: true,
            conditions: ['$intol intolerance'],
          ));
        }
      } else {
        final custom = _allergenDetector.detectCustomAllergy(
          intol,
          ingredients,
          rawText,
        );
        if (custom.inContains) {
          warnings.add(PersonalWarning(
            type: PersonalWarningType.condition,
            severity: highStrictness ? WarningSeverity.avoid : WarningSeverity.caution,
            target: custom.source,
            reason:
                'Contains $intol (${custom.source}): listed in your food intolerances.',
            measured: true,
            conditions: ['$intol intolerance'],
          ));
        }
      }
    }

    // ── Foods to Avoid ───────────────────────────────────────────
    final foodsToAvoid = profile.foodsToAvoid
        .map((f) => f.toLowerCase().trim())
        .where((f) => f.isNotEmpty)
        .toList();
    for (final item in foodsToAvoid) {
      final custom = _allergenDetector.detectCustomAllergy(
        item,
        ingredients,
        rawText,
      );
      if (custom.inContains) {
        warnings.add(PersonalWarning(
          type: PersonalWarningType.condition,
          severity: highStrictness ? WarningSeverity.avoid : WarningSeverity.caution,
          target: custom.source,
          reason: 'Contains ${custom.source}: listed in your foods to avoid.',
          measured: true,
          conditions: ['avoid: $item'],
        ));
      }
    }

    // ── Diet Type & Dietary Restrictions ─────────────────────────
    final diet = profile.dietType.trim().toLowerCase();
    final rawLower = rawText.toLowerCase();
    bool hasTerm(List<String> terms) {
      for (final term in terms) {
        if (RegExp(r'\b' + RegExp.escape(term) + r'\b', caseSensitive: false)
            .hasMatch(rawLower)) {
          return true;
        }
        for (final ing in ingredients) {
          if (ing.name.toLowerCase().contains(term)) return true;
        }
      }
      return false;
    }

    if (diet == 'vegan') {
      const nonVegan = [
        'milk', 'dairy', 'butter', 'ghee', 'paneer', 'cheese', 'cream',
        'whey', 'casein', 'lactose', 'egg', 'honey', 'chicken', 'meat',
        'beef', 'pork', 'mutton', 'fish', 'shrimp', 'gelatin',
      ];
      if (hasTerm(nonVegan)) {
        warnings.add(PersonalWarning(
          type: PersonalWarningType.condition,
          severity: highStrictness ? WarningSeverity.avoid : WarningSeverity.caution,
          target: 'Vegan diet',
          reason: 'Contains animal-derived ingredients that conflict with a Vegan diet.',
          measured: true,
          conditions: ['diet: vegan'],
        ));
      }
    } else if (diet == 'vegetarian' || diet == 'jain') {
      const nonVeg = [
        'chicken', 'meat', 'beef', 'pork', 'mutton', 'lamb', 'fish',
        'anchovy', 'shrimp', 'crab', 'lobster', 'gelatin', 'lard', 'tallow',
        'egg',
      ];
      if (hasTerm(nonVeg)) {
        warnings.add(PersonalWarning(
          type: PersonalWarningType.condition,
          severity: highStrictness ? WarningSeverity.avoid : WarningSeverity.caution,
          target: '${profile.dietType} diet',
          reason:
              'Contains non-vegetarian/egg ingredients that conflict with your ${profile.dietType} diet.',
          measured: true,
          conditions: ['diet: $diet'],
        ));
      }
      if (diet == 'jain' &&
          hasTerm(const ['onion', 'garlic', 'potato', 'carrot', 'radish', 'beetroot'])) {
        warnings.add(PersonalWarning(
          type: PersonalWarningType.condition,
          severity: highStrictness ? WarningSeverity.avoid : WarningSeverity.caution,
          target: 'Jain diet',
          reason: 'Contains root/allium ingredients (onion, garlic, or potato) restricted in a Jain diet.',
          measured: true,
          conditions: ['diet: jain'],
        ));
      }
    } else if (diet == 'eggetarian') {
      const meatFish = [
        'chicken', 'meat', 'beef', 'pork', 'mutton', 'lamb', 'fish',
        'anchovy', 'shrimp', 'crab', 'lobster', 'gelatin', 'lard', 'tallow',
      ];
      if (hasTerm(meatFish)) {
        warnings.add(PersonalWarning(
          type: PersonalWarningType.condition,
          severity: highStrictness ? WarningSeverity.avoid : WarningSeverity.caution,
          target: 'Eggetarian diet',
          reason: 'Contains meat/fish ingredients that conflict with an Eggetarian diet.',
          measured: true,
          conditions: ['diet: eggetarian'],
        ));
      }
    } else if (diet == 'pescatarian') {
      const landMeat = [
        'chicken', 'meat', 'beef', 'pork', 'mutton', 'lamb', 'gelatin', 'lard', 'tallow',
      ];
      if (hasTerm(landMeat)) {
        warnings.add(PersonalWarning(
          type: PersonalWarningType.condition,
          severity: highStrictness ? WarningSeverity.avoid : WarningSeverity.caution,
          target: 'Pescatarian diet',
          reason: 'Contains meat/poultry ingredients that conflict with a Pescatarian diet.',
          measured: true,
          conditions: ['diet: pescatarian'],
        ));
      }
    }

    return _groupWarnings(warnings);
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
      severity: WarningSeverity.caution,
        target: ing.name,
      reason: '${ing.name}: $nutrientWord source ($conditionLabel)',
        estimatedFromIngredients: false,
        measured: true,
        conditions: [conditionLabel],
      );
    }

    return PersonalWarning(
      type: PersonalWarningType.condition,
      severity: WarningSeverity.caution,
      target: ing.name,
      reason: 'Estimated from ingredients: ${ing.name} is $nutrientWord source ($conditionLabel)',
      estimatedFromIngredients: true,
      measured: false,
      conditions: [conditionLabel],
    );
  }

  PersonalWarning _buildGeneralProxyWarning(IngredientModel ingredient, String cause) =>
      PersonalWarning(
        type: PersonalWarningType.condition,
        severity: WarningSeverity.caution,
        target: ingredient.name,
        reason: 'Estimated from ingredients: ${ingredient.name} is a $cause',
        estimatedFromIngredients: true,
        measured: false,
        conditions: const ['general'],
      );

  bool _isAdditiveClass(IngredientModel ingredient) {
    if (ingredient.tags.contains('whole_food')) return false;
    final type = ingredient.type.toLowerCase().trim();
    return type != 'whole food' && type != 'compound' &&
        type != 'neutral food ingredient';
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

  List<PersonalWarning> _groupWarnings(List<PersonalWarning> input) {
    final grouped = <String, PersonalWarning>{};
    for (final warning in input) {
      final normalizedTarget = warning.target.toLowerCase().contains('milk') ? 'milk' : warning.target.toLowerCase();
      final key = '${warning.type.name}|$normalizedTarget|${warning.measured}';
      final prior = grouped[key];
      if (prior == null) {
        grouped[key] = warning;
        continue;
      }
      final conditions = <String>{...prior.conditions, ...warning.conditions}.toList();
      final severity = prior.severity == WarningSeverity.avoid || warning.severity == WarningSeverity.avoid
          ? WarningSeverity.avoid
          : WarningSeverity.caution;
      final cause = _causeFromReason(prior.reason);
      final target = normalizedTarget == 'milk' ? 'Milk' : prior.target;
      grouped[key] = PersonalWarning(
        type: prior.type,
        severity: severity,
        target: target,
        reason: normalizedTarget == 'milk'
            ? '$target: contains dairy (${conditions.join(', ')})'
            : '$target: $cause (${conditions.join(', ')})',
        estimatedFromIngredients: prior.estimatedFromIngredients || warning.estimatedFromIngredients,
        measured: prior.measured || warning.measured,
        conditions: conditions,
      );
    }
    final out = grouped.values.toList();
    out.sort((a, b) {
      final rankA = a.severity == WarningSeverity.avoid ? 0 : 1;
      final rankB = b.severity == WarningSeverity.avoid ? 0 : 1;
      return rankA.compareTo(rankB);
    });
    return out;
  }

  String _causeFromReason(String reason) {
    final lower = reason.toLowerCase();
    if (lower.contains('sodium')) return 'sodium source';
    if (lower.contains('sugar')) return 'sugar source';
    if (lower.contains('fat')) return 'fat source';
    if (lower.contains('contains') || lower.contains('milk')) return 'contains milk';
    return 'condition relevant';
  }
}

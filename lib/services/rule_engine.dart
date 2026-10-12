import 'dart:math';
import 'ingredient_lookup_service.dart';

/// ─────────────────────────────────────────────────────────────────
/// RuleEngine
/// ─────────────────────────────────────────────────────────────────
/// Takes OpenFoodFacts nutrient data + decoded ingredients +
/// user health profile → produces a structured AnalysisResult.
/// NO AI API needed. All logic is threshold-based and rule-driven.
/// Sources: WHO, FSSAI, EU Traffic Light system.
/// ─────────────────────────────────────────────────────────────────

class RuleEngine {
  final List<NutrientThreshold> thresholds;

  RuleEngine({required this.thresholds});

  AnalysisResult analyse({
    required Map<String, dynamic> nutriments,
    required DecodedIngredientsList decoded,
    required List<AllergenResult> allergens,
    required UserHealthProfile userProfile,
  }) {
    final pros = <AnalysisPoint>[];
    final cons = <AnalysisPoint>[];
    final warnings = <AnalysisPoint>[];
    int score = 100;

    // STEP 1: Nutrient Analysis
    final nutrientFindings = _analyseNutrients(nutriments, userProfile);
    for (final f in nutrientFindings) {
      if (f.sentiment == Sentiment.positive) {
        pros.add(f);
        score += 3;
      } else if (f.sentiment == Sentiment.negative) {
        cons.add(f);
        score -= f.severity == Severity.high ? 15 : 8;
      }
    }

    // STEP 2: Ingredient / E-Code Analysis
    final ingredientFindings = _analyseIngredients(decoded);
    for (final f in ingredientFindings) {
      if (f.sentiment == Sentiment.positive) {
        pros.add(f);
      } else if (f.sentiment == Sentiment.negative) {
        cons.add(f);
        score -= f.severity == Severity.high ? 12 : 6;
      }
    }

    // STEP 3: Allergen Warnings
    final allergenFindings = _analyseAllergens(allergens, userProfile);
    warnings.addAll(allergenFindings);
    if (allergenFindings.any((f) => f.severity == Severity.high)) {
      score -= 30;
    }

    // STEP 4: Health Profile Flags
    final profileFindings = _analyseForHealthProfile(
      nutriments, decoded, userProfile,
    );
    for (final f in profileFindings) {
      if (f.sentiment == Sentiment.negative) {
        warnings.add(f);
        score -= f.severity == Severity.high ? 20 : 10;
      }
    }

    // STEP 5: Bonus points
    score += _calculateBonusPoints(nutriments, decoded);
    score = score.clamp(0, 100);

    return AnalysisResult(
      score: score,
      verdict: _verdict(score, warnings),
      pros: pros,
      cons: cons,
      warnings: warnings,
      recommendation: _buildRecommendation(score, warnings, userProfile),
    );
  }

  // ── STEP 1: NUTRIENT ANALYSIS ─────────────────────────────────
  List<AnalysisPoint> _analyseNutrients(
    Map<String, dynamic> nutriments,
    UserHealthProfile profile,
  ) {
    final findings = <AnalysisPoint>[];

    for (final threshold in thresholds) {
      final rawVal = nutriments[threshold.nutrientKey];
      if (rawVal == null) continue;

      final value = (rawVal as num).toDouble();
      final level = threshold.classify(value);

      final isBeneficial = ['fiber_100g', 'proteins_100g']
          .contains(threshold.nutrientKey);

      if (isBeneficial) {
        if (level == 'HIGH' || level == 'MODERATE') {
          findings.add(AnalysisPoint(
            label: 'Good source of ${threshold.displayName}',
            detail:
                '${value.toStringAsFixed(1)}${threshold.unit} per 100g — helps with satiety and digestion.',
            sentiment: Sentiment.positive,
            severity: Severity.low,
            source: threshold.source ?? 'FSSAI',
            nutrientKey: threshold.nutrientKey,
          ));
        }
        continue;
      }

      if (level == 'HIGH') {
        final isUserConcern = threshold.concernFor != null &&
            profile.conditions.any(
              (c) => threshold.concernFor!.toLowerCase().contains(c.toLowerCase()),
            );

        findings.add(AnalysisPoint(
          label: 'High ${threshold.displayName}',
          detail:
              '${value.toStringAsFixed(1)}${threshold.unit} per 100g — exceeds the ${threshold.source ?? "WHO"} recommended limit of ${threshold.highPer100g}${threshold.unit}/100g.',
          sentiment: Sentiment.negative,
          severity: isUserConcern ? Severity.high : Severity.medium,
          source: threshold.source ?? 'WHO',
          nutrientKey: threshold.nutrientKey,
        ));
      } else if (level == 'LOW') {
        findings.add(AnalysisPoint(
          label: 'Low ${threshold.displayName}',
          detail:
              '${value.toStringAsFixed(1)}${threshold.unit} per 100g — within healthy limits.',
          sentiment: Sentiment.positive,
          severity: Severity.low,
          source: threshold.source ?? 'WHO',
          nutrientKey: threshold.nutrientKey,
        ));
      }
    }

    return findings;
  }

  // ── STEP 2: INGREDIENT / E-CODE ANALYSIS ─────────────────────
  List<AnalysisPoint> _analyseIngredients(DecodedIngredientsList decoded) {
    final findings = <AnalysisPoint>[];

    for (final e in decoded.eCodes) {
      if (e.riskLevel == RiskLevel.avoid) {
        findings.add(AnalysisPoint(
          label: '${e.code} — ${e.name}',
          detail: e.description ?? 'Classified as AVOID by health authorities.',
          sentiment: Sentiment.negative,
          severity: Severity.high,
          source: _bestSource(e.euStatus, e.fssaiStatus, e.whoStatus),
          tag: e.category,
        ));
      } else if (e.riskLevel == RiskLevel.caution) {
        findings.add(AnalysisPoint(
          label: '${e.code} — ${e.name}',
          detail: e.description ?? 'Use with caution.',
          sentiment: Sentiment.negative,
          severity: Severity.medium,
          source: _bestSource(e.euStatus, e.fssaiStatus, e.whoStatus),
          tag: e.category,
        ));
      }

      if (e.bannedIn != null && e.bannedIn!.isNotEmpty) {
        findings.add(AnalysisPoint(
          label: '${e.code} banned in some countries',
          detail: 'Banned in: ${e.bannedIn}.',
          sentiment: Sentiment.negative,
          severity: Severity.medium,
          source: 'EU / International',
          tag: 'Regulatory',
        ));
      }

      if (!e.veganFlag) {
        findings.add(AnalysisPoint(
          label: '${e.code} may not be vegan',
          detail: '${e.name} can be derived from animal sources.',
          sentiment: Sentiment.negative,
          severity: Severity.low,
          source: 'FSSAI',
          tag: 'Vegan',
        ));
      }
    }

    for (final ing in decoded.ingredients) {
      if (ing.riskLevel == RiskLevel.avoid) {
        findings.add(AnalysisPoint(
          label: ing.displayName,
          detail: ing.healthImpact ?? ing.whatItIs ?? 'Classified as AVOID.',
          sentiment: Sentiment.negative,
          severity: Severity.high,
          source: 'WHO / FSSAI',
          tag: ing.category,
        ));
      } else if (ing.riskLevel == RiskLevel.caution) {
        findings.add(AnalysisPoint(
          label: ing.displayName,
          detail: ing.healthImpact ?? ing.whatItIs ?? 'Use with caution.',
          sentiment: Sentiment.negative,
          severity: Severity.medium,
          source: 'WHO / FSSAI',
          tag: ing.category,
        ));
      }

      if (!ing.isNatural && ing.riskLevel != RiskLevel.safe) {
        findings.add(AnalysisPoint(
          label: '${ing.displayName} is artificial',
          detail: 'This ingredient is synthetically produced.',
          sentiment: Sentiment.negative,
          severity: Severity.low,
          source: 'FSSAI',
          tag: 'Artificial',
        ));
      }
    }

    return findings;
  }

  // ── STEP 3: ALLERGEN ANALYSIS ─────────────────────────────────
  List<AnalysisPoint> _analyseAllergens(
    List<AllergenResult> allergens,
    UserHealthProfile profile,
  ) {
    final findings = <AnalysisPoint>[];

    for (final allergen in allergens) {
      final isUserAllergy = profile.allergens
          .any((a) => a.toLowerCase() == allergen.allergenKey.toLowerCase());

      findings.add(AnalysisPoint(
        label: 'Contains ${allergen.displayName}',
        detail: allergen.description ?? 'Known allergen detected in ingredients.',
        sentiment: Sentiment.negative,
        severity: isUserAllergy ? Severity.high : Severity.medium,
        source: allergen.euListed ? 'EU Regulation 1169/2011' : 'FSSAI',
        tag: 'Allergen',
        isPersonalWarning: isUserAllergy,
      ));
    }

    return findings;
  }

  // ── STEP 4: HEALTH PROFILE MATCHING ──────────────────────────
  List<AnalysisPoint> _analyseForHealthProfile(
    Map<String, dynamic> nutriments,
    DecodedIngredientsList decoded,
    UserHealthProfile profile,
  ) {
    final findings = <AnalysisPoint>[];

    for (final condition in profile.conditions) {
      switch (condition.toLowerCase()) {
        case 'diabetic':
          final sugar = _getNum(nutriments, 'sugars_100g');

          if (sugar > 15) {
            findings.add(AnalysisPoint(
              label: 'Not suitable for diabetics',
              detail:
                  'Sugar content of ${sugar.toStringAsFixed(1)}g/100g is too high for diabetes management. WHO recommends keeping free sugar under 25g/day total.',
              sentiment: Sentiment.negative,
              severity: Severity.high,
              source: 'WHO / ADA Guidelines',
              tag: 'Diabetes',
              isPersonalWarning: true,
            ));
          }

          final hasMaltodextrin = decoded.ingredients
              .any((i) => i.rawName.contains('maltodextrin'));
          final hasHFCS = decoded.ingredients
              .any((i) => i.rawName.contains('high fructose'));

          if (hasMaltodextrin || hasHFCS) {
            findings.add(AnalysisPoint(
              label: 'Contains high-GI ingredient',
              detail: hasMaltodextrin
                  ? 'Maltodextrin has a very high glycaemic index and spikes blood sugar rapidly.'
                  : 'High Fructose Corn Syrup is strongly linked to insulin resistance and type 2 diabetes.',
              sentiment: Sentiment.negative,
              severity: Severity.high,
              source: 'ADA / WHO',
              tag: 'Diabetes',
              isPersonalWarning: true,
            ));
          }
          break;

        case 'hypertensive':
          final salt = _getNum(nutriments, 'salt_100g');
          final sodium = _getNum(nutriments, 'sodium_100g');
          final saltEquiv = salt > 0 ? salt : sodium / 400;

          if (saltEquiv > 0.6) {
            findings.add(AnalysisPoint(
              label: 'High sodium — avoid if on BP medication',
              detail:
                  'Salt content of ${saltEquiv.toStringAsFixed(2)}g/100g is above the safe limit for hypertension patients. WHO recommends less than 5g salt per day total.',
              sentiment: Sentiment.negative,
              severity: Severity.high,
              source: 'WHO Global Action Plan / FSSAI',
              tag: 'Hypertension',
              isPersonalWarning: true,
            ));
          }

          final hasMsg = decoded.eCodes.any((e) => e.code == 'E621') ||
              decoded.ingredients
                  .any((i) => i.rawName.contains('monosodium glutamate'));
          if (hasMsg) {
            findings.add(AnalysisPoint(
              label: 'Contains MSG — extra hidden sodium',
              detail:
                  'MSG (E621) adds significant sodium beyond what is listed as "salt" on the label. Hypertension patients should avoid MSG-heavy products.',
              sentiment: Sentiment.negative,
              severity: Severity.high,
              source: 'FSSAI / Hypertension guidelines',
              tag: 'Hypertension',
              isPersonalWarning: true,
            ));
          }
          break;

        case 'obese':
          final calories = _getNum(nutriments, 'energy-kcal_100g');

          if (calories > 400) {
            findings.add(AnalysisPoint(
              label: 'Very high calorie density',
              detail:
                  '${calories.toStringAsFixed(0)} kcal per 100g. High-calorie dense foods make portion control difficult for weight management.',
              sentiment: Sentiment.negative,
              severity: Severity.high,
              source: 'FSSAI / WHO Obesity Guidelines',
              tag: 'Weight Management',
              isPersonalWarning: true,
            ));
          }

          final hasTransFat = decoded.ingredients.any((i) =>
              i.rawName.contains('hydrogenated') ||
              i.rawName.contains('trans fat'));
          if (hasTransFat) {
            findings.add(AnalysisPoint(
              label: 'Contains trans fats — weight risk',
              detail:
                  'Trans fats promote visceral fat accumulation and are particularly harmful for obesity management.',
              sentiment: Sentiment.negative,
              severity: Severity.high,
              source: 'WHO REPLACE Initiative',
              tag: 'Weight Management',
              isPersonalWarning: true,
            ));
          }
          break;

        case 'gluten-sensitive':
        case 'celiac':
          final hasGluten = decoded.ingredients
              .any((i) => i.allergenType == 'gluten');
          if (hasGluten) {
            findings.add(AnalysisPoint(
              label: 'Contains gluten — NOT safe for celiac',
              detail:
                  'This product contains gluten-bearing ingredients. Celiac patients must strictly avoid all gluten.',
              sentiment: Sentiment.negative,
              severity: Severity.high,
              source: 'Celiac Disease Foundation / FSSAI',
              tag: 'Celiac',
              isPersonalWarning: true,
            ));
          }
          break;
      }
    }

    return findings;
  }

  // ── STEP 5: BONUS POINTS ──────────────────────────────────────
  int _calculateBonusPoints(
    Map<String, dynamic> nutriments,
    DecodedIngredientsList decoded,
  ) {
    int bonus = 0;

    final totalIngredients =
        decoded.eCodes.length + decoded.ingredients.length + decoded.unknownTerms.length;
    if (totalIngredients <= 5) bonus += 10;
    if (totalIngredients <= 3) bonus += 5;

    if (decoded.avoidCount == 0) bonus += 8;
    if (_getNum(nutriments, 'fiber_100g') >= 6) bonus += 5;
    if (_getNum(nutriments, 'proteins_100g') >= 10) bonus += 5;

    final southampton6 = ['E102', 'E104', 'E110', 'E122', 'E124', 'E129'];
    final hasSouthampton = decoded.eCodes.any((e) => southampton6.contains(e.code));
    if (!hasSouthampton) bonus += 3;

    return min(bonus, 20);
  }

  Verdict _verdict(int score, List<AnalysisPoint> warnings) {
    final hasPersonalWarning = warnings.any((w) => w.isPersonalWarning);
    if (hasPersonalWarning) return Verdict.personalRisk;
    if (score >= 75) return Verdict.safe;
    if (score >= 50) return Verdict.moderate;
    return Verdict.avoid;
  }

  String _buildRecommendation(
    int score,
    List<AnalysisPoint> warnings,
    UserHealthProfile profile,
  ) {
    final personalWarnings = warnings.where((w) => w.isPersonalWarning).toList();

    if (personalWarnings.isNotEmpty) {
      final topConcern = personalWarnings.first;
      return 'Based on your health profile, this product may not be suitable. '
          '${topConcern.label}: ${topConcern.detail}';
    }

    if (score >= 75) {
      return 'This product scores well overall. Enjoy in moderation as part of a balanced diet.';
    }
    if (score >= 50) {
      return 'This product has some concerns. Consider limiting consumption and check the highlighted ingredients.';
    }
    return 'This product has significant health concerns. We recommend avoiding or choosing a healthier alternative.';
  }

  double _getNum(Map<String, dynamic> map, String key) {
    final val = map[key];
    if (val == null) return 0.0;
    return (val as num).toDouble();
  }

  String _bestSource(String? eu, String? fssai, String? who) {
    if (who != null && who.toLowerCase().contains('not')) return 'WHO';
    if (eu != null && eu.toLowerCase().contains('banned')) return 'EU';
    if (fssai != null) return 'FSSAI';
    return 'WHO / FSSAI';
  }
}

// ──────────────────────────────────────────────────────────────────
//  RESULT MODELS
// ──────────────────────────────────────────────────────────────────

enum Sentiment { positive, negative }
enum Severity { low, medium, high }
enum Verdict { safe, moderate, avoid, personalRisk }

class AnalysisPoint {
  final String label;
  final String detail;
  final Sentiment sentiment;
  final Severity severity;
  final String source;
  final String? tag;
  final String? nutrientKey;
  final bool isPersonalWarning;

  const AnalysisPoint({
    required this.label,
    required this.detail,
    required this.sentiment,
    required this.severity,
    required this.source,
    this.tag,
    this.nutrientKey,
    this.isPersonalWarning = false,
  });

  Map<String, dynamic> toJson() => {
        'label': label,
        'detail': detail,
        'sentiment': sentiment.name,
        'severity': severity.name,
        'source': source,
        if (tag != null) 'tag': tag,
        if (nutrientKey != null) 'nutrientKey': nutrientKey,
        'isPersonalWarning': isPersonalWarning,
      };
}

class AnalysisResult {
  final int score;
  final Verdict verdict;
  final List<AnalysisPoint> pros;
  final List<AnalysisPoint> cons;
  final List<AnalysisPoint> warnings;
  final String recommendation;

  const AnalysisResult({
    required this.score,
    required this.verdict,
    required this.pros,
    required this.cons,
    required this.warnings,
    required this.recommendation,
  });

  Map<String, dynamic> toJson() => {
        'score': score,
        'verdict': verdict.name,
        'recommendation': recommendation,
        'pros': pros.map((p) => p.toJson()).toList(),
        'cons': cons.map((c) => c.toJson()).toList(),
        'warnings': warnings.map((w) => w.toJson()).toList(),
      };
}

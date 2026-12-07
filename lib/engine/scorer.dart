import '../models/ingredient_model.dart';
import '../models/nutrition_flag.dart';
import '../models/verdict.dart';
import 'nutriscore_calculator.dart';

/// Confidence level of the composite quality score.
enum ScoreConfidence { high, partial, low }

/// Component breakdown of the 0–100 quality score.
///
/// - When nutrition is available:
///   `nutrition` is `0..60`, `additives` is `0..25`, `processing` is `0..15`.
/// - When nutrition is unavailable:
///   `nutrition` is `null` (its 60-pt weight is redistributed proportionally
///   across `additives` [0..25] and `processing` [0..15] to yield 0–100).
class ScoreBreakdown {
  final int? nutrition;
  final int additives;
  final int processing;

  const ScoreBreakdown({
    required this.nutrition,
    required this.additives,
    required this.processing,
  });

  Map<String, dynamic> toJson() => {
        'nutrition': nutrition,
        'additives': additives,
        'processing': processing,
      };

  factory ScoreBreakdown.fromJson(Map<String, dynamic> json) {
    return ScoreBreakdown(
      nutrition: json['nutrition'] as int?,
      additives: json['additives'] as int? ?? 0,
      processing: json['processing'] as int? ?? 0,
    );
  }
}

/// Scorer
/// ──────
/// Nutrition-dominated 0–100 quality score (tuned for 30 pilot products):
///
/// FINAL FORMULA:
///   1. Nutrition component (60 pts, when nutrients are available):
///      - Compute Nutri-Score raw points = (energy + sugars + satFat + sodium)
///        minus (fiber + proteins), using stricter beverage energy/sugar
///        thresholds for drinks.
///      - Map raw points via a grade-based, non-linear 0–60 curve with anchors:
///          Grade A (raw <= -1)  : midpoint 58 (raw -10.. -1 -> 60..52)
///          Grade B (raw 0..2)   : midpoint 46 (raw   0..  2 -> 50..42)
///          Grade C (raw 3..10)  : midpoint 30 (raw   3.. 10 -> 38..22)
///          Grade D (raw 11..18) : midpoint 14 (raw  11.. 18 -> 20.. 8)
///          Grade E (raw >= 19)  : midpoint  3 (raw  19.. 30 ->  6.. 0)
///        (interpolated linearly by raw points within each grade).
///      - Sugary beverages (sugar >= 8 g / 100 ml) use the beverage scale and
///        are capped at most 12 nutrition points:
///          min(mapped, round(12 - (sugars - 8.0) * 1.5).clamp(0, 12))
///      - When nutrients are unavailable, omit Nutrition (`null`), redistribute
///        its 60-pt weight proportionally across Additives + Processing:
///          rawPartial = round((additives + processing) * 100.0 / 40.0)
///        and cap partial scores at 70 (`min(rawPartial, 70)`).
///
///   2. Additive component (25 pts):
///      - Start at 25; floor at 0.
///      - Only matched food additives (`type` not `'whole food'` and not
///        `'compound'`) are penalised: `avoid` = −8, `caution` = −3.
///      - Plain matched ingredients (`Sugar`, `Palm Oil`, `Salt`, etc.) incur
///        0 additive penalty (captured by Nutrition).
///      - Unmatched plain tokens incur 0 penalty.
///      - Unmatched additive-like tokens (E/INS-like codes, `"flavour"`,
///        `"flavor"`, `"colour"`, `"color"`, `"emulsifier"`, `"preservative"`,
///        `"sweetener"`, `"stabilis(z)er"`, `"thickener"`, etc.) = −3 each.
///
///   3. Processing component (15 pts):
///      - NOVA 1 = 15, NOVA 2 = 12, NOVA 3 = 7, NOVA 4 = 0.
///
///   4. Beverage handling:
///      - Detects beverages from product name / liquid ingredients.
///      - Sugary drinks (`sugars_100g >= 8g` or `sugars_100g > 5g` / `sugar_source`)
///        are capped at 49 (never Safe-range).
///      - Sweetened diet drinks (sweetener additive or non-nutritive sweetener
///        keyword in beverage) are capped at 55 (never Safe-range).
///
///   5. Confidence:
///      - `high`: nutrition available AND `matched.isNotEmpty` AND
///        `unmatched.length <= matched.length * 2`.
///      - `partial`: nutrition missing with matched ingredients, OR nutrition
///        available with no/sparse ingredient matches.
///      - `low`: nutrition missing AND (`matched.isEmpty` OR
///        `unmatched.length > matched.length * 2`).
///
///   General verdict (before personalisation):
///     0–39              → Verdict.avoid
///     40–69 or no match → Verdict.caution
///     70–100            → Verdict.safe
class Scorer {
  final NutriScoreCalculator _nutriScoreCalculator = NutriScoreCalculator();

  static final RegExp _additiveTokenRegex = RegExp(
    r'\b(?:(?:e|ins)\s*\d{3,4}[a-z]?|flavou?r(?:ing)?s?|colou?r(?:ing|ant)?s?|emulsifiers?|preservatives?|sweeteners?|stabili[sz]ers?|thickeners?|humectants?|anti-?caking|acidity\s+regulators?|raising\s+agents?|glazing\s+agents?|gelling\s+agents?|foaming\s+agents?|antioxidants?)\b',
    caseSensitive: false,
  );

  static final RegExp _beverageNameRegex = RegExp(
    r'\b(?:cola|soda|pop|soft\s*drink|energy\s*drink|juice|nectar|lemonade|iced\s*tea|squash|beverage|drink|tonic|fizz|shake|smoothie)\b',
    caseSensitive: false,
  );

  static final RegExp _dietSweetenerTextRegex = RegExp(
    r'\b(?:aspartame|acesulfame|sucralose|saccharin|cyclamate|neotame|stevia|e950|e951|e952|e954|e955|e960)\b',
    caseSensitive: false,
  );

  ScoreResult calculate({
    required List<IngredientModel> matched,
    required List<String> unmatched,
    required List<NutritionFlag> nutritionFlags,
    required int novaScore,
    Map<String, dynamic>? nutriments,
    bool? nutritionAvailable,
    String productName = '',
    String rawText = '',
  }) {
    final hasNutrition = nutritionAvailable ??
        (nutriments != null && nutriments.isNotEmpty) ||
        nutritionFlags.isNotEmpty;

    final isBeverage = _isBeverage(
      productName: productName,
      rawText: rawText,
      matched: matched,
    );

    // ── 1. Nutrition component (0–60, non-linear grade curve) ─────
    int? nutritionScore;
    if (hasNutrition) {
      final rawPoints = _nutriScoreCalculator.calculateRawPoints(
        nutriments,
        isBeverage: isBeverage,
      );
      var mapped = _mapNutriScoreRawTo60(rawPoints);

      if (isBeverage) {
        final sugars = _readDouble(nutriments, 'sugars_100g') ?? 0.0;
        if (sugars >= 8.0) {
          final cap = (12 - ((sugars - 8.0) * 1.5)).round().clamp(0, 12);
          if (mapped > cap) mapped = cap;
        }
      }
      nutritionScore = mapped;
    }

    // ── 2. Additive component (0–25) ─────────────────────────────
    int additiveScore = 25;
    for (final ing in matched) {
      if (!_isAdditive(ing)) continue;
      if (ing.risk == RiskLevel.avoid) {
        additiveScore -= 8;
      } else if (ing.risk == RiskLevel.caution) {
        additiveScore -= 3;
      }
    }
    for (final token in unmatched) {
      if (_looksLikeAdditive(token)) {
        additiveScore -= 3;
      }
    }
    additiveScore = additiveScore.clamp(0, 25);

    // ── 3. Processing component (0–15) ───────────────────────────
    final int processingScore;
    switch (novaScore) {
      case 1:
        processingScore = 15;
        break;
      case 2:
        processingScore = 12;
        break;
      case 3:
        processingScore = 7;
        break;
      case 4:
      default:
        processingScore = 0;
        break;
    }

    // ── Combine (with redistribution + 70 cap when nutrition missing) ──
    int score;
    if (nutritionScore != null) {
      score = (nutritionScore + additiveScore + processingScore).clamp(0, 100);
    } else {
      final redistributed =
          (((additiveScore + processingScore) * 100.0) / 40.0).round();
      score = redistributed.clamp(0, 70);
    }

    // ── Beverage handling ────────────────────────────────────────
    if (isBeverage) {
      final sugars = _readDouble(nutriments, 'sugars_100g') ?? 0.0;
      final hasSugarSource =
          matched.any((i) => i.tags.contains('sugar_source'));
      final isSugaryDrink =
          (hasNutrition && sugars > 5.0) || hasSugarSource;
      final isDietSweetenedDrink =
          matched.any((i) => i.type.toLowerCase() == 'sweetener') ||
              _dietSweetenerTextRegex.hasMatch(rawText.toLowerCase());

      if (isSugaryDrink && score > 49) {
        score = 49;
      } else if (isDietSweetenedDrink && score > 55) {
        score = 55;
      }
    }

    // ── Confidence ───────────────────────────────────────────────
    final bool sparseCoverage =
        matched.isEmpty || unmatched.length > matched.length * 2;
    final ScoreConfidence confidence;
    if (hasNutrition && !sparseCoverage) {
      confidence = ScoreConfidence.high;
    } else if (!hasNutrition && sparseCoverage) {
      confidence = ScoreConfidence.low;
    } else {
      confidence = ScoreConfidence.partial;
    }

    // ── Verdict + Pros/Cons ──────────────────────────────────────
    final verdict = _verdict(score, matched);

    final pros = _generatePros(matched);
    final cons = _generateCons(matched);

    return ScoreResult(
      score: score,
      verdict: verdict,
      pros: pros,
      cons: cons,
      confidence: confidence,
      breakdown: ScoreBreakdown(
        nutrition: nutritionScore,
        additives: additiveScore,
        processing: processingScore,
      ),
    );
  }

  /// Grade-based non-linear mapping onto 0–60 with anchors:
  /// A = 58, B = 46, C = 30, D = 14, E = 3 (interpolated within each grade).
  static int _mapNutriScoreRawTo60(int raw) {
    if (raw <= -1) {
      // Grade A: raw -10 -> 60, -5 -> 58, -1 -> 52
      if (raw <= -5) {
        final t = ((-5 - raw) / 5.0).clamp(0.0, 1.0);
        return (58 + t * 2).round().clamp(52, 60);
      }
      final t = ((raw - (-5)) / 4.0).clamp(0.0, 1.0);
      return (58 - t * 6).round().clamp(52, 60);
    }
    if (raw <= 2) {
      // Grade B: raw 0 -> 50, 1 -> 46, 2 -> 42
      return (50 - raw * 4).clamp(42, 50);
    }
    if (raw <= 10) {
      // Grade C: raw 3 -> 38, 6.5 -> 30, 10 -> 22
      final t = (raw - 3) / 7.0;
      return (38 - t * 16).round().clamp(22, 38);
    }
    if (raw <= 18) {
      // Grade D: raw 11 -> 20, 14.5 -> 14, 18 -> 8
      final t = (raw - 11) / 7.0;
      return (20 - t * 12).round().clamp(8, 20);
    }
    // Grade E: raw 19 -> 6, 24 -> 3, >= 30 -> 0
    if (raw <= 24) {
      final t = (raw - 19) / 5.0;
      return (6 - t * 3).round().clamp(3, 6);
    }
    final t = ((raw - 24) / 6.0).clamp(0.0, 1.0);
    return (3 - t * 3).round().clamp(0, 3);
  }

  static bool _isAdditive(IngredientModel ing) {
    if (ing.tags.contains('whole_food')) return false;
    final t = ing.type.toLowerCase().trim();
    return t != 'whole food' &&
        t != 'compound' &&
        t != 'neutral food ingredient';
  }

  static bool _looksLikeAdditive(String token) {
    return _additiveTokenRegex.hasMatch(token);
  }

  static bool _isBeverage({
    required String productName,
    required String rawText,
    required List<IngredientModel> matched,
  }) {
    if (_beverageNameRegex.hasMatch(productName)) return true;
    final lower = rawText.toLowerCase();
    if (lower.contains('carbonated water') ||
        lower.contains('sparkling water') ||
        lower.contains('soda water') ||
        lower.contains('tonic water')) {
      return true;
    }
    if (matched.isNotEmpty &&
        matched.first.id.toLowerCase() == 'water' &&
        (matched.any((i) => i.type.toLowerCase() == 'sweetener') ||
            matched.any((i) => i.tags.contains('sugar_source')) ||
            _dietSweetenerTextRegex.hasMatch(lower))) {
      return true;
    }
    return false;
  }

  static double? _readDouble(Map<String, dynamic>? map, String key) {
    if (map == null) return null;
    final val = map[key];
    if (val == null) return null;
    if (val is num) return val.toDouble();
    return num.tryParse(val.toString().trim())?.toDouble();
  }

  Verdict _verdict(int score, List<IngredientModel> matched) {
    if (score < 40) return Verdict.avoid;
    if (score < 70 || matched.isEmpty) return Verdict.caution;
    return Verdict.safe;
  }

  bool _isCleanString(String text) {
    if (text.length < 10) return false;
    if (RegExp(r'^\d').hasMatch(text)) return false;
    if (RegExp(r'\d-[A-Z]').hasMatch(text)) return false;
    return true;
  }

  List<String> _generatePros(List<IngredientModel> matched) {
    final safeIngs = matched.where((i) => i.risk == RiskLevel.safe);
    final prosList = <String>{};

    for (final ing in safeIngs) {
      bool foundCleanEffect = false;
      for (final effect in ing.effects) {
        if (_isCleanString(effect)) {
          prosList.add(effect);
          foundCleanEffect = true;
        }
      }
      if (!foundCleanEffect) {
        prosList.add('Generally recognized as safe (${ing.name})');
      }
    }
    return prosList.toList();
  }

  List<String> _generateCons(List<IngredientModel> matched) {
    final concerningIngs = matched.where((i) => i.risk != RiskLevel.safe);
    final consList = <String>{};

    for (final ing in concerningIngs) {
      for (final effect in ing.effects) {
        if (_isCleanString(effect)) {
          consList.add('${ing.name}: $effect');
        }
      }
    }
    return consList.take(5).toList();
  }
}

/// Output of [Scorer.calculate].
class ScoreResult {
  final int score;
  final Verdict verdict;
  final List<String> pros;
  final List<String> cons;
  final ScoreConfidence confidence;
  final ScoreBreakdown breakdown;

  const ScoreResult({
    required this.score,
    required this.verdict,
    required this.pros,
    required this.cons,
    required this.confidence,
    required this.breakdown,
  });
}

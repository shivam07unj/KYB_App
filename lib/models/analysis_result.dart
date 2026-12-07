import 'dart:convert';
import '../engine/scorer.dart';
import 'ingredient_model.dart';
import 'nutrition_flag.dart';
import 'personal_warning.dart';
import 'verdict.dart';

/// OFF metadata enrichment note attached to an unmatched ingredient token.
/// Displayed as `"OFF data"` for cross-check only; never alters the score.
class OffTokenNote {
  final String token;
  final String note;
  final List<String> tags;

  const OffTokenNote({
    required this.token,
    required this.note,
    this.tags = const [],
  });

  Map<String, dynamic> toJson() => {
        'token': token,
        'note': note,
        'tags': tags,
      };

  factory OffTokenNote.fromJson(Map<String, dynamic> json) {
    return OffTokenNote(
      token: json['token'] as String? ?? '',
      note: json['note'] as String? ?? '',
      tags: List<String>.from(json['tags'] as List? ?? []),
    );
  }
}

/// Open Food Facts product-level tags returned from OFF API / cache.
/// Shown as `"OFF data"` cross-check only; never overrides our rule-based score.
class OffCrossCheck {
  final int? novaGroup;
  final String? nutriScoreGrade;
  final List<String> additivesTags;
  final List<String> allergensTags;
  final List<String> tracesTags;
  final List<String> ingredientsAnalysisTags;
  final List<OffTokenNote> tokenNotes;

  const OffCrossCheck({
    this.novaGroup,
    this.nutriScoreGrade,
    this.additivesTags = const [],
    this.allergensTags = const [],
    this.tracesTags = const [],
    this.ingredientsAnalysisTags = const [],
    this.tokenNotes = const [],
  });

  bool get isEmpty =>
      novaGroup == null &&
      (nutriScoreGrade == null || nutriScoreGrade!.isEmpty) &&
      additivesTags.isEmpty &&
      allergensTags.isEmpty &&
      tracesTags.isEmpty &&
      ingredientsAnalysisTags.isEmpty &&
      tokenNotes.isEmpty;

  bool get isNotEmpty => !isEmpty;

  OffTokenNote? noteForToken(String token) {
    final norm = token.trim().toLowerCase();
    for (final n in tokenNotes) {
      if (n.token.toLowerCase() == norm) return n;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        if (novaGroup != null) 'nova_group': novaGroup,
        if (nutriScoreGrade != null) 'nutriscore_grade': nutriScoreGrade,
        'additives_tags': additivesTags,
        'allergens_tags': allergensTags,
        'traces_tags': tracesTags,
        'ingredients_analysis_tags': ingredientsAnalysisTags,
        'token_notes': tokenNotes.map((t) => t.toJson()).toList(),
      };

  factory OffCrossCheck.fromJson(Map<String, dynamic> json) {
    return OffCrossCheck(
      novaGroup: int.tryParse(json['nova_group']?.toString() ?? ''),
      nutriScoreGrade: json['nutriscore_grade']?.toString(),
      additivesTags: _safeStrings(json['additives_tags']),
      allergensTags: _safeStrings(json['allergens_tags']),
      tracesTags: _safeStrings(json['traces_tags']),
      ingredientsAnalysisTags: _safeStrings(json['ingredients_analysis_tags']),
      tokenNotes: (json['token_notes'] as List<dynamic>? ?? [])
          .map((e) => OffTokenNote.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  static List<String> _safeStrings(dynamic value) => value is List
      ? value.where((e) => e != null).map((e) => e.toString()).toList()
      : const [];
}

/// AnalysisResult
/// ──────────────
/// The complete output of AnalysisService.analyze().
/// Serialisable to/from JSON for SQLite caching.

class AnalysisResult {
  final String productName;
  final String brand;
  final String? imageUrl;

  /// Ingredients successfully matched in the DB
  final List<IngredientModel> ingredients;

  /// Ingredient tokens that could not be resolved
  final List<String> unknownIngredients;

  /// Nutrition traffic-light flags
  final List<NutritionFlag> nutritionFlags;

  /// Raw OFF nutriments map for the Nutrition Table UI
  final Map<String, dynamic>? nutriments;

  /// Personalised health warnings based on UserProfile (formatted strings)
  final List<String> warnings;

  /// Structured warnings `{type, severity, target, reason, measured, conditions}`
  final List<PersonalWarning> personalWarnings;

  /// Composite quality score 0–100 ("Product Quality")
  final int healthScore;

  /// Ingredient-proxy deductions applied when nutrition is unavailable.
  final int estimatedProxyPenalty;

  /// Final three-level verdict: safe | caution | avoid
  final Verdict verdict;

  /// Human-readable reasons explaining [verdict]
  final List<String> verdictReasons;

  String get verdictLabel => verdict.label;

  /// Positive attributes of the product
  final List<String> pros;

  /// Negative attributes / concerns
  final List<String> cons;

  /// 1-4 scale representing unprocessed to ultra-processed
  final int novaScore;

  /// "A", "B", "C", "D", or "E" based on OpenFoodFacts nutritional data
  final String nutriScore;

  /// Detected definite allergen groups
  final List<String> allergens;

  /// Cross-contamination advisory allergen groups ("may contain ...", "traces of ...")
  final List<String> allergenMayContain;

  /// True if product is likely vegetarian
  final bool isVegetarian;

  /// True if product is likely vegan
  final bool isVegan;

  /// True if a profile with at least one condition or allergy was applied
  final bool hasPersonalData;

  /// True when quantitative nutrition values were available for this scan
  final bool nutritionAvailable;

  /// Score confidence (`high`, `partial`, `low`)
  final ScoreConfidence confidence;

  /// Component breakdown `{nutrition, additives, processing}`
  final ScoreBreakdown? breakdown;

  /// Optional Open Food Facts cross-check tags (for display only)
  final OffCrossCheck? offData;

  /// Origin of the scanned ingredient list (`"Open Food Facts"`, `"label photo"`,
  /// `"manual entry"`, or `"meal estimate"`).
  final String scanSource;

  /// True when this analysis came from a reference meal recipe rather than a
  /// packaged product label / lab measurement.
  final bool isMealEstimate;

  /// Reference citation for a meal estimate (from `dishes.json`).
  final String mealSource;

  /// Typical serving size in grams for a meal estimate.
  final int? mealPortionG;

  /// True when OFF returned non-English ingredients with no `ingredients_text_en`.
  final bool ingredientsNotInEnglish;

  String get displayScanSource {
    if (scanSource.isNotEmpty) return scanSource;
    if (isMealEstimate) return 'meal estimate';
    return offData != null ? 'Open Food Facts' : 'label photo';
  }

  String get confidenceLabel {
    final effective = !nutritionAvailable && confidence == ScoreConfidence.high
        ? ScoreConfidence.partial
        : confidence;
    switch (effective) {
      case ScoreConfidence.high:
        return 'High confidence';
      case ScoreConfidence.partial:
        return 'Partial confidence';
      case ScoreConfidence.low:
        return 'Low confidence';
    }
  }

  const AnalysisResult({
    required this.productName,
    required this.brand,
    this.imageUrl,
    required this.ingredients,
    required this.unknownIngredients,
    required this.nutritionFlags,
    this.nutriments,
    required this.warnings,
    this.personalWarnings = const [],
    required this.healthScore,
    this.estimatedProxyPenalty = 0,
    required this.verdict,
    this.verdictReasons = const [],
    required this.pros,
    required this.cons,
    this.novaScore = 1,
    this.nutriScore = 'C',
    this.allergens = const [],
    this.allergenMayContain = const [],
    this.isVegetarian = true,
    this.isVegan = false,
    this.hasPersonalData = false,
    this.nutritionAvailable = true,
    this.confidence = ScoreConfidence.high,
    this.breakdown,
    this.offData,
    this.scanSource = '',
    this.isMealEstimate = false,
    this.mealSource = '',
    this.mealPortionG,
    this.ingredientsNotInEnglish = false,
  });

  // ── Serialisation ────────────────────────────────────────────────

  Map<String, dynamic> toJson() => {
        'productName': productName,
        'brand': brand,
        'imageUrl': imageUrl,
        'ingredients': ingredients.map((i) => i.toJson()).toList(),
        'unknownIngredients': unknownIngredients,
        'nutritionFlags': nutritionFlags.map((f) => f.toJson()).toList(),
        'nutriments': nutriments,
        'warnings': warnings,
        'personalWarnings': personalWarnings.map((w) => w.toJson()).toList(),
        'healthScore': healthScore,
        'estimatedProxyPenalty': estimatedProxyPenalty,
        'verdict': verdict.name,
        'verdictReasons': verdictReasons,
        'pros': pros,
        'cons': cons,
        'novaScore': novaScore,
        'nutriScore': nutriScore,
        'allergens': allergens,
        'allergenMayContain': allergenMayContain,
        'isVegetarian': isVegetarian,
        'isVegan': isVegan,
        'hasPersonalData': hasPersonalData,
        'nutritionAvailable': nutritionAvailable,
        'confidence': confidence.name,
        'breakdown': breakdown?.toJson(),
        if (offData != null) 'offData': offData!.toJson(),
        if (scanSource.isNotEmpty) 'scanSource': scanSource,
        if (isMealEstimate) 'isMealEstimate': isMealEstimate,
        if (mealSource.isNotEmpty) 'mealSource': mealSource,
        if (mealPortionG != null) 'mealPortionG': mealPortionG,
        if (ingredientsNotInEnglish)
          'ingredientsNotInEnglish': ingredientsNotInEnglish,
      };

  /// JSON string for storage in SQLite TEXT column
  String toJsonString() => jsonEncode(toJson());

  factory AnalysisResult.fromJson(Map<String, dynamic> json) {
    final confStr = (json['confidence'] as String? ?? 'high').toLowerCase();
    final ScoreConfidence conf;
    switch (confStr) {
      case 'low':
        conf = ScoreConfidence.low;
        break;
      case 'partial':
        conf = ScoreConfidence.partial;
        break;
      default:
        conf = (json['nutritionAvailable'] as bool? ?? true)
            ? ScoreConfidence.high
            : ScoreConfidence.partial;
    }

    return AnalysisResult(
      productName: json['productName'] as String? ?? '',
      brand: json['brand'] as String? ?? '',
      imageUrl: json['imageUrl'] as String?,
      ingredients: (json['ingredients'] as List<dynamic>? ?? [])
          .map((e) => IngredientModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      unknownIngredients:
          List<String>.from(json['unknownIngredients'] as List? ?? []),
      nutritionFlags: (json['nutritionFlags'] as List<dynamic>? ?? [])
          .map((e) => NutritionFlag.fromJson(e as Map<String, dynamic>))
          .toList(),
      nutriments: json['nutriments'] as Map<String, dynamic>?,
      warnings: List<String>.from(json['warnings'] as List? ?? []),
      personalWarnings: (json['personalWarnings'] as List<dynamic>? ?? [])
          .map((e) => PersonalWarning.fromJson(e as Map<String, dynamic>))
          .toList(),
      healthScore: json['healthScore'] as int? ?? 50,
      estimatedProxyPenalty: json['estimatedProxyPenalty'] as int? ?? 0,
      verdict: verdictFromString(json['verdict'] as String?),
      verdictReasons:
          List<String>.from(json['verdictReasons'] as List? ?? []),
      pros: List<String>.from(json['pros'] as List? ?? []),
      cons: List<String>.from(json['cons'] as List? ?? []),
      novaScore: json['novaScore'] as int? ?? 1,
      nutriScore: json['nutriScore'] as String? ?? 'C',
      allergens: List<String>.from(json['allergens'] as List? ?? []),
      allergenMayContain:
          List<String>.from(json['allergenMayContain'] as List? ?? []),
      isVegetarian: json['isVegetarian'] as bool? ?? true,
      isVegan: json['isVegan'] as bool? ?? false,
      hasPersonalData: json['hasPersonalData'] as bool? ?? false,
      nutritionAvailable: json['nutritionAvailable'] as bool? ?? true,
      confidence: conf,
      breakdown: json['breakdown'] is Map<String, dynamic>
          ? ScoreBreakdown.fromJson(json['breakdown'] as Map<String, dynamic>)
          : null,
      offData: json['offData'] is Map<String, dynamic>
          ? OffCrossCheck.fromJson(json['offData'] as Map<String, dynamic>)
          : null,
      scanSource: json['scanSource'] as String? ?? '',
      isMealEstimate: json['isMealEstimate'] as bool? ?? false,
      mealSource: json['mealSource'] as String? ?? '',
      mealPortionG: (json['mealPortionG'] as num?)?.toInt(),
      ingredientsNotInEnglish:
          json['ingredientsNotInEnglish'] as bool? ?? false,
    );
  }

  /// Deserialise from a JSON string (as stored in SQLite)
  factory AnalysisResult.fromJsonString(String raw) {
    return AnalysisResult.fromJson(
        jsonDecode(raw) as Map<String, dynamic>);
  }

  // ── Convenience getters ──────────────────────────────────────────

  int get avoidCount =>
      ingredients.where((i) => i.risk == RiskLevel.avoid).length;

  int get cautionCount =>
      ingredients.where((i) => i.risk == RiskLevel.caution).length;

  int get safeCount =>
      ingredients.where((i) => i.risk == RiskLevel.safe).length;
}

import 'dart:convert';
import 'ingredient_model.dart';
import 'nutrition_flag.dart';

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

  /// Personalised health warnings based on UserProfile
  final List<String> warnings;

  /// Composite health score 0–100
  final int healthScore;

  /// Text verdict e.g. "Great choice!" | "Caution advised"
  final String verdict;

  /// Positive attributes of the product
  final List<String> pros;

  /// Negative attributes / concerns
  final List<String> cons;

  /// 1-4 scale representing unprocessed to ultra-processed
  final int novaScore;

  /// "A", "B", "C", "D", or "E" based on OpenFoodFacts nutritional data
  final String nutriScore;

  /// Detected allergen groups
  final List<String> allergens;

  /// True if product is likely vegetarian
  final bool isVegetarian;

  /// True if product is likely vegan
  final bool isVegan;

  const AnalysisResult({
    required this.productName,
    required this.brand,
    this.imageUrl,
    required this.ingredients,
    required this.unknownIngredients,
    required this.nutritionFlags,
    this.nutriments,
    required this.warnings,
    required this.healthScore,
    required this.verdict,
    required this.pros,
    required this.cons,
    this.novaScore = 1,
    this.nutriScore = 'C',
    this.allergens = const [],
    this.isVegetarian = true,
    this.isVegan = false,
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
        'healthScore': healthScore,
        'verdict': verdict,
        'pros': pros,
        'cons': cons,
        'novaScore': novaScore,
        'nutriScore': nutriScore,
        'allergens': allergens,
        'isVegetarian': isVegetarian,
        'isVegan': isVegan,
      };

  /// JSON string for storage in SQLite TEXT column
  String toJsonString() => jsonEncode(toJson());

  factory AnalysisResult.fromJson(Map<String, dynamic> json) {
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
      healthScore: json['healthScore'] as int? ?? 50,
      verdict: json['verdict'] as String? ?? 'Could not fully analyze',
      pros: List<String>.from(json['pros'] as List? ?? []),
      cons: List<String>.from(json['cons'] as List? ?? []),
      novaScore: json['novaScore'] as int? ?? 1,
      nutriScore: json['nutriScore'] as String? ?? 'C',
      allergens: List<String>.from(json['allergens'] as List? ?? []),
      isVegetarian: json['isVegetarian'] as bool? ?? true,
      isVegan: json['isVegan'] as bool? ?? false,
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

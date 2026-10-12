import '../models/product_model.dart';
import '../models/user_profile_model.dart';
import '../models/analysis_result.dart';
import '../models/nutrition_flag.dart';
import '../models/search_result_model.dart';
import 'analysis_service.dart';
import 'openfoodfacts_service.dart';

/// ApiService
/// ──────────
/// Web-compatible entry point for all product analysis.
/// Uses the JSON-based IngredientDB + AnalysisService (no sqflite),
/// so it works on Flutter Web, Android, and iOS equally.
///
/// OpenFoodFacts is the only external network call (free, no API key).

class ApiService {
  static final OpenFoodFactsService _off = OpenFoodFactsService();
  static final AnalysisService _analysis = AnalysisService();

  /// Scan a product by barcode.
  ///   1. Fetches product from OpenFoodFacts
  ///   2. Runs AnalysisService (JSON DB + WHO thresholds)
  ///   3. Returns ProductModel ready for the UI
  static Future<ProductModel> scanBarcode({
    required String barcode,
    UserProfileModel? userProfile,
  }) async {
    final off = await _off.fetchByBarcode(barcode);
    final result = _analysis.analyze(
      ingredientsText: off.ingredientsText,
      nutriments: off.nutriments,
      productName: off.name,
      brand: off.brand,
      imageUrl: off.imageUrl,
      userProfile: userProfile,
    );
    return _toProductModel(result, barcode);
  }

  /// Analyse ingredients from manually typed text.
  ///   Works fully offline — no network call needed.
  static Future<ProductModel> analyzeIngredients({
    required String ingredients,
    required String productName,
    UserProfileModel? userProfile,
    Map<String, dynamic>? nutriments,
  }) async {
    final result = _analysis.analyze(
      ingredientsText: ingredients,
      nutriments: nutriments,
      productName: productName,
      userProfile: userProfile,
    );
    return _toProductModel(
        result, DateTime.now().millisecondsSinceEpoch.toString());
  }

  /// Search products by query string.
  /// Used for lightweight product discovery screens.
  static Future<List<SearchResultModel>> searchProducts(String query) async {
    return _off.searchProducts(query);
  }

  // ── Internal mapper ─────────────────────────────────────────────

  /// Maps AnalysisResult → ProductModel (the shape the UI expects).
  static ProductModel _toProductModel(AnalysisResult r, String id) {
    // Score 0–100 → rating 1–5
    final rating = (r.healthScore / 20).round().clamp(1, 5);

    // Derive recommendation string from verdict text
    final recommendation = _verdictToRecommendation(r.verdict);

    // Build allergy/warning list for the allergens field
    final allergens = r.warnings
        .where((w) => w.contains('Allergen') || w.contains('allergen'))
        .map((w) => w.replaceAll(RegExp(r'^[^:]+:\s*'), '').trim())
        .where((s) => s.isNotEmpty)
        .toList();

    // Full ingredient text from matched + unknown
    final ingredientTokens = [
      ...r.ingredients.map((i) => i.name),
      ...r.unknownIngredients,
    ].join(', ');

    // Health summary = verdict + nutrition highlights
    final redFlags = r.nutritionFlags
        .where((f) => f.severity == NutritionSeverity.red)
        .map((f) => f.label)
        .toList();
    final healthSummary = redFlags.isEmpty
        ? 'Score: ${r.healthScore}/100 — ${r.verdict}'
        : 'Score: ${r.healthScore}/100 — ${r.verdict}. High in: ${redFlags.join(", ")}';

    // Personal advice = first warning or a generic note
    final personalAdvice = r.warnings.isNotEmpty
        ? r.warnings.first
        : 'Eat in moderation as part of a balanced diet.';

    return ProductModel(
      id: id,
      name: r.productName.isEmpty ? 'Scanned Product' : r.productName,
      brand: r.brand,
      imageUrl: r.imageUrl ?? '',
      ingredients: ingredientTokens,
      rating: rating,
      pros: r.pros,
      cons: r.cons,
      allergens: allergens,
      isVeg: true, // OpenFoodFacts veg detection not in free API
      healthSummary: healthSummary,
      recommendation: recommendation,
      personalAdvice: personalAdvice,
      analysis: r,
    );
  }

  static String _verdictToRecommendation(String verdict) {
    final v = verdict.toLowerCase();
    if (v.contains('great')) return 'EAT';
    if (v.contains('avoid')) return 'AVOID';
    return 'MODERATE';
  }
}

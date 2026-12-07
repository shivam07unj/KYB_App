import '../models/product_model.dart';
import '../models/analysis_result.dart';
import '../models/dish_model.dart';
import '../models/nutrition_flag.dart';
import '../models/ocr_fallback_context.dart';
import '../models/search_result_model.dart';
import '../models/verdict.dart';
import 'analysis_service.dart';
import 'openfoodfacts_service.dart';

/// Thrown by [ApiService.scanBarcode] when the product exists in Open Food Facts
/// (`status == 1`) but its `ingredients_text` is empty or shorter than 10 chars,
/// allowing the UI to trigger OCR label fallback while keeping OFF nutriments.
class MissingIngredientsException implements Exception {
  final String barcode;
  final OFFProduct offProduct;

  const MissingIngredientsException({
    required this.barcode,
    required this.offProduct,
  });

  OcrFallbackContext toFallbackContext() {
    final offCrossCheck = (offProduct.novaGroup != null ||
            (offProduct.nutriscoreGrade?.isNotEmpty ?? false) ||
            offProduct.additivesTags.isNotEmpty ||
            offProduct.allergensTags.isNotEmpty ||
            offProduct.tracesTags.isNotEmpty ||
            offProduct.ingredientsAnalysisTags.isNotEmpty)
        ? OffCrossCheck(
            novaGroup: offProduct.novaGroup,
            nutriScoreGrade: offProduct.nutriscoreGrade,
            additivesTags: offProduct.additivesTags,
            allergensTags: offProduct.allergensTags,
            tracesTags: offProduct.tracesTags,
            ingredientsAnalysisTags: offProduct.ingredientsAnalysisTags,
          )
        : null;

    return OcrFallbackContext(
      barcode: barcode,
      productName: offProduct.name,
      brand: offProduct.brand,
      imageUrl: offProduct.imageUrl,
      nutriments:
          offProduct.nutriments.isEmpty ? null : offProduct.nutriments,
      offData: offCrossCheck,
    );
  }

  @override
  String toString() =>
      'MissingIngredientsException: barcode $barcode has insufficient ingredients text.';
}

/// ApiService
/// ──────────
/// Web-compatible entry point for all product analysis.
/// Uses the JSON-based IngredientDB + AnalysisService (no sqflite),
/// so it works on Flutter Web, Android, and iOS equally.
///
/// Always resolves the active user profile via [AnalysisService.analyzeCurrent]
/// (`UserProfileService().current()`).
///
/// OpenFoodFacts is the only external network call (free, no API key).

class ApiService {
  static OpenFoodFactsService _off = OpenFoodFactsService();
  static final AnalysisService _analysis = AnalysisService();

  /// Allows unit tests to inject a mock [OpenFoodFactsService].
  static void setOffServiceForTesting(OpenFoodFactsService service) {
    _off = service;
  }

  /// Minimum non-whitespace ingredient text length required from OFF before
  /// triggering the label-photo (OCR) fallback.
  static const int minOffIngredientsLength = 10;

  /// Scan a product by barcode.
  ///   1. Fetches product from OpenFoodFacts (or local cache, 8s cap)
  ///   2. If ingredientsText is empty or shorter than 10 characters, throws
  ///      [MissingIngredientsException] carrying the partial OFF product so
  ///      the UI can prompt for OCR and merge OFF nutriments.
  ///   3. Runs AnalysisService with current user profile + OFF cross-check tags
  ///   4. Falls back to OFF token lookup (cached, <= 8s) for any still-unexplained
  ///      unknown tokens without ever overriding the rule-based score.
  static Future<ProductModel> scanBarcode({
    required String barcode,
  }) async {
    final off = await _off.fetchByBarcode(barcode);
    if (!off.ingredientsNotInEnglish &&
        off.ingredientsText.trim().length < minOffIngredientsLength) {
      throw MissingIngredientsException(barcode: barcode, offProduct: off);
    }

    var result = await _analysis.analyzeCurrent(
      ingredientsText: off.ingredientsText,
      nutriments: off.nutriments,
      productName: off.name,
      brand: off.brand,
      imageUrl: off.imageUrl,
      offProduct: off,
      scanSource: 'Open Food Facts',
    );

    final remainingUnknown = result.unknownIngredients
        .where((t) => result.offData?.noteForToken(t) == null)
        .toList();
    if (remainingUnknown.isNotEmpty) {
      final tokenLookups = await _off.lookupUnknownTokens(remainingUnknown);
      if (tokenLookups.isNotEmpty) {
        result = await _analysis.analyzeCurrent(
          ingredientsText: off.ingredientsText,
          nutriments: off.nutriments,
          productName: off.name,
          brand: off.brand,
          imageUrl: off.imageUrl,
          offProduct: off,
          tokenLookups: tokenLookups,
          scanSource: 'Open Food Facts',
        );
      }
    }

    return _toProductModel(result, barcode);
  }

  /// Analyse ingredients from OCR label photo or manually entered text.
  /// Merges optional [nutriments] / [brand] / [imageUrl] / [existingOffData]
  /// (e.g. from a partial Open Food Facts hit) with the recognised ingredients.
  static Future<ProductModel> analyzeIngredients({
    required String ingredients,
    required String productName,
    String brand = '',
    String? imageUrl,
    Map<String, dynamic>? nutriments,
    OffCrossCheck? existingOffData,
    String? barcode,
    String scanSource = 'label photo',
    bool enableOnlineFallback = true,
  }) async {
    var result = await _analysis.analyzeCurrent(
      ingredientsText: ingredients,
      nutriments: nutriments,
      productName: productName,
      brand: brand,
      imageUrl: imageUrl,
      existingOffData: existingOffData,
      scanSource: scanSource,
    );

    if (enableOnlineFallback && result.unknownIngredients.isNotEmpty) {
      final tokenLookups =
          await _off.lookupUnknownTokens(result.unknownIngredients);
      if (tokenLookups.isNotEmpty) {
        result = await _analysis.analyzeCurrent(
          ingredientsText: ingredients,
          nutriments: nutriments,
          productName: productName,
          brand: brand,
          imageUrl: imageUrl,
          existingOffData: existingOffData,
          tokenLookups: tokenLookups,
          scanSource: scanSource,
        );
      }
    }

    return _toProductModel(
      result,
      (barcode != null && barcode.isNotEmpty)
          ? barcode
          : DateTime.now().millisecondsSinceEpoch.toString(),
    );
  }

  /// Analyse a dish/meal from `dishes.json` using the exact same [AnalysisService]
  /// pipeline as packaged products (ingredients text + per-100g reference nutriments).
  ///
  /// Photo dish recognition is a future step; this method accepts a [DishModel]
  /// produced by [MealInput] (currently dish-name search, later an image classifier).
  static Future<ProductModel> analyzeMeal(DishModel dish) async {
    final result = await _analysis.analyzeCurrent(
      ingredientsText: dish.ingredientsText,
      nutriments: dish.nutriments,
      productName: dish.name,
      brand: '${dish.category} • ~${dish.typicalPortionG}g portion',
      scanSource: 'meal estimate',
      isMealEstimate: true,
      mealSource: dish.source,
      mealPortionG: dish.typicalPortionG,
    );
    return _toProductModel(result, 'meal_${dish.id}');
  }

  /// Re-evaluates a previously saved/scanned [ProductModel] against the current
  /// active user profile (used when re-opening items from History or Recent Scans).
  static Future<ProductModel> reanalyzeWithCurrentProfile(
    ProductModel product,
  ) async {
    if (product.ingredients.trim().isEmpty && product.analysis == null) {
      return product;
    }
    final result = await _analysis.analyzeCurrent(
      ingredientsText: product.ingredients,
      nutriments: product.analysis?.nutriments,
      productName: product.name,
      brand: product.brand,
      imageUrl: product.imageUrl.isEmpty ? null : product.imageUrl,
      existingOffData: product.analysis?.offData,
      scanSource: product.analysis?.displayScanSource ?? '',
      isMealEstimate: product.analysis?.isMealEstimate ?? false,
      mealSource: product.analysis?.mealSource ?? '',
      mealPortionG: product.analysis?.mealPortionG,
      ingredientsNotInEnglish:
          product.analysis?.ingredientsNotInEnglish ?? false,
    );
    return _toProductModel(
      result,
      product.id,
      scannedAt: product.scannedAt,
    );
  }

  /// Search products by query string.
  /// Used for lightweight product discovery screens.
  static Future<List<SearchResultModel>> searchProducts(String query) async {
    return _off.searchProducts(query);
  }

  // ── Internal mapper ─────────────────────────────────────────────

  /// Maps AnalysisResult → ProductModel (the shape the UI expects).
  static ProductModel _toProductModel(
    AnalysisResult r,
    String id, {
    DateTime? scannedAt,
  }) {
    // Score 0–100 → rating 1–5
    final rating = (r.healthScore / 20).round().clamp(1, 5);

    final recommendation = r.verdict.label;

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

    // Health summary = quality score + verdict + nutrition highlights
    final redFlags = r.nutritionFlags
        .where((f) => f.severity == NutritionSeverity.red)
        .map((f) => f.label)
        .toList();
    final healthSummary = redFlags.isEmpty
        ? 'Product Quality: ${r.healthScore}/100 — ${r.verdict.label}'
        : 'Product Quality: ${r.healthScore}/100 — ${r.verdict.label}. High in: ${redFlags.join(", ")}';

    // Personal advice is only populated when the user has personal data.
    final String personalAdvice = r.hasPersonalData
        ? (r.verdictReasons.isNotEmpty
            ? r.verdictReasons.first
            : 'No conflicts found with your health profile.')
        : '';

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
      verdict: r.verdict,
      verdictReasons: r.verdictReasons,
      personalAdvice: personalAdvice,
      analysis: r,
      scannedAt: scannedAt,
    );
  }
}

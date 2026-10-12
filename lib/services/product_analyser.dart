import 'dart:convert';
import 'package:http/http.dart' as http;
import 'ingredient_lookup_service.dart';
import 'rule_engine.dart';

/// ─────────────────────────────────────────────────────────────────
/// ProductAnalyser
/// ─────────────────────────────────────────────────────────────────
/// Orchestrates the full scan pipeline:
///   1. Fetch product from OpenFoodFacts (free, no API key)
///   2. Decode ingredients via local SQLite DB
///   3. Detect allergens
///   4. Run the Rule Engine (no AI — WHO/FSSAI/EU logic)
///   5. Return AnalysisResult
/// ─────────────────────────────────────────────────────────────────

class ProductAnalyser {
  static final ProductAnalyser instance = ProductAnalyser._();
  ProductAnalyser._();

  final IngredientLookupService _lookupService = IngredientLookupService();
  RuleEngine? _ruleEngine;

  /// Call once at app startup — or lazily on first scan
  Future<void> init() async {
    if (_ruleEngine != null) return;
    final thresholds = await _lookupService.getAllThresholds();
    _ruleEngine = RuleEngine(thresholds: thresholds);
  }

  /// Fetch product by barcode from OpenFoodFacts, then analyse
  Future<ScanResult> analyseBarcode(
    String barcode,
    UserHealthProfile userProfile,
  ) async {
    await init();

    // 1. Check local cache first
    final cached = await _lookupService.getCachedJson(barcode);
    Map<String, dynamic> json;

    if (cached != null) {
      json = jsonDecode(cached) as Map<String, dynamic>;
    } else {
      // 2. Fetch from OpenFoodFacts (free, no key)
      final url =
          'https://world.openfoodfacts.org/api/v2/product/$barcode.json';
      final response = await http.get(
        Uri.parse(url),
        headers: {'User-Agent': 'KnowYourBite/1.0 (hackathon-app)'},
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        throw Exception('Product not found (HTTP ${response.statusCode})');
      }

      json = jsonDecode(response.body) as Map<String, dynamic>;
      if ((json['status'] as int? ?? 0) != 1) {
        throw Exception('Product not found in OpenFoodFacts for barcode $barcode');
      }

      // Cache for offline use
      await _lookupService.cacheProduct(barcode, json);
    }

    final product = OpenFoodFactsProduct.fromJson(json);
    final result = await _analyseProduct(product, userProfile);

    return ScanResult(product: product, analysis: result);
  }

  /// Analyse from raw ingredients text (for manual text entry / OCR result)
  Future<ScanResult> analyseText({
    required String ingredientsText,
    required String productName,
    required UserHealthProfile userProfile,
    Map<String, dynamic>? nutriments,
  }) async {
    await init();

    final product = OpenFoodFactsProduct(
      name: productName,
      ingredientsText: ingredientsText,
      nutriments: nutriments ?? {},
    );
    final result = await _analyseProduct(product, userProfile);

    return ScanResult(product: product, analysis: result);
  }

  Future<AnalysisResult> _analyseProduct(
    OpenFoodFactsProduct product,
    UserHealthProfile userProfile,
  ) async {
    final ingredientsText = product.ingredientsText ?? '';

    // Decode ingredients using local SQLite DB
    final decoded =
        await _lookupService.decodeFullIngredientsList(ingredientsText);

    // Detect allergens the user cares about
    final allergens = await _lookupService.getMatchingAllergens(
      ingredientsText,
      userProfile.allergens,
    );

    // Run the rule engine (no AI — pure logic)
    return _ruleEngine!.analyse(
      nutriments: product.nutriments,
      decoded: decoded,
      allergens: allergens,
      userProfile: userProfile,
    );
  }
}

// ──────────────────────────────────────────────────────────────────
//  OpenFoodFacts Product Wrapper
// ──────────────────────────────────────────────────────────────────

class OpenFoodFactsProduct {
  final String? barcode;
  final String? name;
  final String? brand;
  final String? imageUrl;
  final String? ingredientsText;
  final Map<String, dynamic> nutriments;
  final List<String> allergensTags;
  final String? nutriscore;
  final String? novaGroup;

  const OpenFoodFactsProduct({
    this.barcode,
    this.name,
    this.brand,
    this.imageUrl,
    this.ingredientsText,
    required this.nutriments,
    this.allergensTags = const [],
    this.nutriscore,
    this.novaGroup,
  });

  factory OpenFoodFactsProduct.fromJson(Map<String, dynamic> json) {
    final p = json['product'] as Map<String, dynamic>? ?? json;
    return OpenFoodFactsProduct(
      barcode: p['code']?.toString() ?? p['_id']?.toString(),
      name: p['product_name'] ?? p['product_name_en'],
      brand: p['brands'],
      imageUrl: p['image_front_url'] ?? p['image_url'],
      ingredientsText:
          p['ingredients_text'] ?? p['ingredients_text_en'],
      nutriments: Map<String, dynamic>.from(p['nutriments'] ?? {}),
      allergensTags:
          List<String>.from(p['allergens_tags'] ?? []),
      nutriscore: p['nutriscore_grade'],
      novaGroup: p['nova_group']?.toString(),
    );
  }
}

/// Holds both product info and analysis result for passing to UI
class ScanResult {
  final OpenFoodFactsProduct product;
  final AnalysisResult analysis;

  const ScanResult({required this.product, required this.analysis});
}

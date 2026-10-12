import '../models/product_model.dart';
import 'product_analyser.dart';
import 'rule_engine.dart';

/// AnalysisMapper
/// ──────────────
/// Converts the backend's AnalysisResult into the frontend's ProductModel
/// so existing UI screens receive the data in the expected shape.

class AnalysisMapper {
  static ProductModel toProductModel({
    required OpenFoodFactsProduct product,
    required AnalysisResult result,
  }) {
    // Map 0–100 score → 1–5 rating
    final rating = (result.score / 20).round().clamp(1, 5);

    // Collect allergen labels from warnings tagged 'Allergen'
    final allergenLabels = result.warnings
        .where((w) => w.tag == 'Allergen')
        .map((w) => w.label.replaceFirst('Contains ', ''))
        .toList();

    // isVeg = false only if a vegan-flagged E-code was found
    final isVeg = !result.cons.any((c) => c.tag == 'Vegan');

    // Build health summary from verdict
    final String healthSummary;
    switch (result.verdict) {
      case Verdict.safe:
        healthSummary = 'This product is a healthy choice overall.';
        break;
      case Verdict.moderate:
        healthSummary = 'This product is acceptable in moderation.';
        break;
      case Verdict.avoid:
        healthSummary = 'This product has significant health concerns.';
        break;
      case Verdict.personalRisk:
        healthSummary = 'This product conflicts with your health profile.';
        break;
    }

    return ProductModel(
      id: product.barcode ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: product.name ?? 'Unknown Product',
      brand: product.brand ?? '',
      imageUrl: product.imageUrl ?? '',
      ingredients: product.ingredientsText ?? '',
      rating: rating,
      pros: result.pros.map((p) => p.label).toList(),
      cons: result.cons.map((c) => c.label).toList(),
      allergens: allergenLabels,
      isVeg: isVeg,
      healthSummary: healthSummary,
      recommendation: result.verdict.name.toUpperCase(),
      personalAdvice: result.recommendation,
    );
  }
}

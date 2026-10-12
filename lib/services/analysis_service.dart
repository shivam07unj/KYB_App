import '../data/db_loader.dart';
import '../engine/ingredient_parser.dart';
import '../engine/nutrition_analyzer.dart';
import '../engine/personalizer.dart';
import '../engine/scorer.dart';
import '../engine/nova_calculator.dart';
import '../engine/nutriscore_calculator.dart';
import '../engine/allergen_detector.dart';
import '../engine/diet_classifier.dart';
import '../models/analysis_result.dart';
import '../models/ingredient_model.dart';
import '../models/user_profile_model.dart';

/// AnalysisService
/// ────────────────
/// High-level entry point for ingredient + nutrition analysis.
///
/// Orchestrates:
///   1. IngredientParser   → match ingredients from text
///   2. NutritionAnalyzer  → nutrition traffic-light flags
///   3. Personalizer       → personalised health warnings
///   4. Scorer             → composite health score + verdict
///   5. Pros / Cons        → derived from matched ingredient risk levels
///
/// Prerequisites:
///   IngredientDB().init() MUST have been called before any analyze() call.
///   (Done in main.dart before runApp)
///
/// analyze() is intentionally synchronous after the DB is loaded.

class AnalysisService {
  // ── Singleton ────────────────────────────────────────────────
  static final AnalysisService _instance = AnalysisService._internal();
  factory AnalysisService() => _instance;
  AnalysisService._internal();

  // ── Engine instances (stateless, safe to reuse) ──────────────
  final IngredientDB _db = IngredientDB();
  final NutritionAnalyzer _nutritionAnalyzer = NutritionAnalyzer();
  final Personalizer _personalizer = Personalizer();
  final Scorer _scorer = Scorer();
  final NovaCalculator _novaCalculator = NovaCalculator();
  final NutriScoreCalculator _nutriScoreCalculator = NutriScoreCalculator();
  final AllergenDetector _allergenDetector = AllergenDetector();
  final DietClassifier _dietClassifier = DietClassifier();

  // ── Public API ───────────────────────────────────────────────

  /// Analyzes [ingredientsText] against the in-memory ingredient DB and
  /// [nutriments] using WHO thresholds, then personalises for [userProfile].
  ///
  /// Returns an [AnalysisResult] with score, verdict, pros, cons, and warnings.
  /// Never throws — returns a safe fallback result on any internal error.
  AnalysisResult analyze({
    required String ingredientsText,
    Map<String, dynamic>? nutriments,
    String productName = '',
    String brand = '',
    String? imageUrl,
    UserProfileModel? userProfile,
  }) {
    try {
      return _doAnalyze(
        ingredientsText: ingredientsText,
        nutriments: nutriments ?? {},
        productName: productName,
        brand: brand,
        imageUrl: imageUrl,
        userProfile: userProfile ?? UserProfileModel(),
      );
    } catch (_) {
      // Absolute safety net — never crash the app
      return AnalysisResult(
        productName: productName,
        brand: brand,
        imageUrl: imageUrl,
        ingredients: const [],
        unknownIngredients: const [],
        nutritionFlags: const [],
        warnings: const ['Analysis encountered an unexpected error.'],
        healthScore: 50,
        verdict: 'Could not fully analyze',
        pros: const [],
        cons: const [],
      );
    }
  }

  // ── Private implementation ───────────────────────────────────

  AnalysisResult _doAnalyze({
    required String ingredientsText,
    required Map<String, dynamic> nutriments,
    required String productName,
    required String brand,
    String? imageUrl,
    required UserProfileModel userProfile,
  }) {
    // ─ Step 1: Parse ingredients ─────────────────────────────────
    final parseResult = IngredientParser(_db).parse(ingredientsText);
    final matched = parseResult.matched;
    final unmatched = parseResult.unmatched;

    // DEBUG: check keys
    print('nutriments keys: ${nutriments.keys}');

    // ─ Step 2: Nutrition analysis ────────────────────────────────
    final nutritionFlags = _nutritionAnalyzer.analyze(nutriments);

    // ─ Step 3: Personalise ───────────────────────────────────────
    final warnings = _personalizer.getWarnings(
      matched,
      nutritionFlags,
      userProfile,
    );

    // ─ Step 4: Pre-calculate classifications for Scorer ───────────
    final novaScore = _novaCalculator.calculate(matched);

    // ─ Step 5: Health score calculation ───────────────────────────
    final scoreResult = _scorer.calculate(
      matched: matched,
      unmatched: unmatched,
      nutritionFlags: nutritionFlags,
      novaScore: novaScore,
    );

    // ─ Step 6: Calculate remaining classifications ────────────────
    final nutriScore = _nutriScoreCalculator.calculate(nutriments);
    final allergens = _allergenDetector.detect(matched, ingredientsText);
    final isVegetarian = _dietClassifier.isVegetarian(matched, ingredientsText);
    final isVegan = _dietClassifier.isVegan(matched, ingredientsText);

    return AnalysisResult(
      productName: productName,
      brand: brand,
      imageUrl: imageUrl,
      ingredients: matched,
      unknownIngredients: unmatched,
      nutritionFlags: nutritionFlags,
      nutriments: nutriments,
      warnings: warnings,
      healthScore: scoreResult.score,
      verdict: scoreResult.verdict,
      pros: scoreResult.pros,
      cons: scoreResult.cons,
      novaScore: novaScore,
      nutriScore: nutriScore,
      allergens: allergens,
      isVegetarian: isVegetarian,
      isVegan: isVegan,
    );
  }
}

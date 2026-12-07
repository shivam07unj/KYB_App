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
import '../models/verdict.dart';
import 'openfoodfacts_service.dart';
import 'user_profile_service.dart';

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

  /// Loads the active profile via [UserProfileService.current] and runs
  /// ingredient + nutrition analysis. Never throws.
  Future<AnalysisResult> analyzeCurrent({
    required String ingredientsText,
    Map<String, dynamic>? nutriments,
    String productName = '',
    String brand = '',
    String? imageUrl,
    OFFProduct? offProduct,
    OffCrossCheck? existingOffData,
    Map<String, OffTokenLookup> tokenLookups = const {},
    String scanSource = '',
    bool isMealEstimate = false,
    String mealSource = '',
    int? mealPortionG,
    bool ingredientsNotInEnglish = false,
  }) async {
    final profile = await UserProfileService().current();
    return analyze(
      ingredientsText: ingredientsText,
      nutriments: nutriments,
      productName: productName,
      brand: brand,
      imageUrl: imageUrl,
      userProfile: profile,
      offProduct: offProduct,
      existingOffData: existingOffData,
      tokenLookups: tokenLookups,
      scanSource: scanSource,
      isMealEstimate: isMealEstimate,
      mealSource: mealSource,
      mealPortionG: mealPortionG,
      ingredientsNotInEnglish: ingredientsNotInEnglish,
    );
  }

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
    OFFProduct? offProduct,
    OffCrossCheck? existingOffData,
    Map<String, OffTokenLookup> tokenLookups = const {},
    String scanSource = '',
    bool isMealEstimate = false,
    String mealSource = '',
    int? mealPortionG,
    bool ingredientsNotInEnglish = false,
  }) {
    try {
      return _doAnalyze(
        ingredientsText: ingredientsText,
        nutriments: nutriments ?? {},
        productName: productName,
        brand: brand,
        imageUrl: imageUrl,
        userProfile: userProfile ?? UserProfileModel(),
        offProduct: offProduct,
        existingOffData: existingOffData,
        tokenLookups: tokenLookups,
        scanSource: scanSource,
        isMealEstimate: isMealEstimate,
        mealSource: mealSource,
        mealPortionG: mealPortionG,
        ingredientsNotInEnglish: ingredientsNotInEnglish,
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
        verdict: Verdict.caution,
        verdictReasons: const ['Analysis encountered an unexpected error.'],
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
    OFFProduct? offProduct,
    OffCrossCheck? existingOffData,
    Map<String, OffTokenLookup> tokenLookups = const {},
    String scanSource = '',
    bool isMealEstimate = false,
    String mealSource = '',
    int? mealPortionG,
    bool ingredientsNotInEnglish = false,
  }) {
    // ─ Step 1: Run allergen detection on RAW text first, then parse ─
    final parseResult = IngredientParser(_db).parse(ingredientsText);
    final matched = parseResult.matched;
    final unmatched = parseResult.unmatched;
    final allergenResult = _allergenDetector.detectDetailed(
      matched,
      ingredientsText,
    );

    // ─ Step 2: Nutrition analysis ────────────────────────────────
    final nutritionResult = _nutritionAnalyzer.analyze(nutriments);
    final nutritionAvailable = nutritionResult.available;
    final nutritionFlags = nutritionResult.flags;

    // ─ Step 3: Pre-calculate NOVA & Quality Score ────────────────
    final novaScore = _novaCalculator.calculate(matched);
    final scoreResult = _scorer.calculate(
      matched: matched,
      unmatched: unmatched,
      nutritionFlags: nutritionFlags,
      novaScore: novaScore,
      nutriments: nutriments,
      nutritionAvailable: nutritionAvailable,
      productName: productName,
      rawText: ingredientsText,
    );
    final proxyPenalty = _proxyScorePenalty(matched, nutritionAvailable);
    final adjustedScore = (scoreResult.score - proxyPenalty).clamp(0, 100).toInt();

    // ─ Step 4: Personalise & Resolve Final Verdict (Rules 1→2→3) ─
    final hasPersonalData = userProfile.hasPersonalData;
    final verdictResult = _personalizer.resolveVerdict(
      qualityScore: adjustedScore,
      ingredients: matched,
      nutritionFlags: nutritionFlags,
      profile: userProfile,
      rawText: ingredientsText,
      allergenResult: allergenResult,
      nutritionAvailable: nutritionAvailable,
    );
    final personalWarnings = verdictResult.warnings;
    final warnings = personalWarnings.map((w) => w.formatted).toList();

    // ─ Step 5: Calculate remaining classifications ────────────────
    final nutriScore = _nutriScoreCalculator.calculate(nutriments);
    final isVegetarian = _dietClassifier.isVegetarian(matched, ingredientsText);
    final isVegan = _dietClassifier.isVegan(matched, ingredientsText);

    // ─ Step 6: Enrich unmatched tokens & cross-check with OFF data ─
    // (Cross-check only — never overrides rule-based score or verdict.)
    final offCrossCheck = (offProduct == null &&
            tokenLookups.isEmpty &&
            existingOffData != null)
        ? existingOffData
        : _buildOffCrossCheck(
            unmatched: unmatched,
            offProduct: offProduct,
            existingOffData: existingOffData,
            tokenLookups: tokenLookups,
          );

    final resolvedScanSource = scanSource.isNotEmpty
        ? scanSource
        : (offProduct != null ? 'Open Food Facts' : 'label photo');

    return AnalysisResult(
      productName: productName,
      brand: brand,
      imageUrl: imageUrl,
      ingredients: matched,
      unknownIngredients: unmatched,
      nutritionFlags: nutritionFlags,
      nutriments: nutriments,
      warnings: warnings,
      personalWarnings: personalWarnings,
      healthScore: adjustedScore,
      estimatedProxyPenalty: proxyPenalty,
      verdict: verdictResult.verdict,
      verdictReasons: verdictResult.verdictReasons,
      pros: scoreResult.pros,
      cons: scoreResult.cons,
      novaScore: novaScore,
      nutriScore: nutriScore,
      allergens: allergenResult.contains.toList(),
      allergenMayContain: allergenResult.mayContain.toList(),
      isVegetarian: isVegetarian,
      isVegan: isVegan,
      hasPersonalData: hasPersonalData,
      nutritionAvailable: nutritionAvailable,
      confidence: scoreResult.confidence,
      breakdown: scoreResult.breakdown,
      offData: offCrossCheck.isNotEmpty ? offCrossCheck : null,
      scanSource: resolvedScanSource,
      isMealEstimate: isMealEstimate,
      mealSource: mealSource,
      mealPortionG: mealPortionG,
      ingredientsNotInEnglish:
          (offProduct?.ingredientsNotInEnglish ?? false) ||
              ingredientsNotInEnglish,
    );
  }

  int _proxyScorePenalty(List<IngredientModel> ingredients, bool hasNutrition) {
    if (hasNutrition) return 0;
    var penalty = 0;
    if (ingredients.asMap().entries.any((e) =>
        e.key < 3 && e.value.tags.contains('sugar_source'))) penalty += 10;
    final fats = ingredients.asMap().entries.where((e) =>
        e.key < 5 && e.value.tags.contains('fat_source')).toList();
    final eligibleFats = fats.where((e) {
      final name = e.value.name.toLowerCase();
      return name.contains('palm oil') || name.contains('hydrogenated') ||
          name.contains('butter');
    }).toList();
    if (eligibleFats.any((e) => e.value.name.toLowerCase().contains('palm oil'))) {
      penalty += 8;
    } else if (eligibleFats.isNotEmpty) {
      penalty += 6;
    }
    if (ingredients.asMap().entries.any((e) =>
        e.key < 5 && e.value.tags.contains('sodium_source'))) penalty += 6;
    final additiveCount = ingredients.where((i) {
      final type = i.type.toLowerCase().trim();
      return !i.tags.contains('whole_food') && type != 'whole food' &&
          type != 'compound' && type != 'neutral food ingredient';
    }).length;
    if (additiveCount >= 3) penalty += 10;
    return penalty;
  }

  OffCrossCheck _buildOffCrossCheck({
    required List<String> unmatched,
    OFFProduct? offProduct,
    OffCrossCheck? existingOffData,
    Map<String, OffTokenLookup> tokenLookups = const {},
  }) {
    final tokenNotes = <OffTokenNote>[];

    for (final rawToken in unmatched) {
      final norm = rawToken.trim().toLowerCase();
      if (norm.isEmpty) continue;
      final slug = norm
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-+|-+$'), '');
      final codeMatch = RegExp(r'^(?:e|ins)\s*(\d{3,4}[a-z]?)$',
              caseSensitive: false)
          .firstMatch(norm)
          ?.group(1);

      final notes = <String>[];
      final matchedTags = <String>[];

      if (offProduct != null) {
        // 1. additives_tags
        for (final tag in offProduct.additivesTags) {
          final low = tag.toLowerCase();
          if ((codeMatch != null && low.endsWith(':e$codeMatch')) ||
              (slug.isNotEmpty && low.contains(slug))) {
            matchedTags.add(tag);
            final bare = _prettyTag(tag);
            final baseNum = codeMatch?.replaceAll(RegExp(r'[a-z]+$'), '');
            final baseIng = baseNum != null ? _db.getByCode('e$baseNum') : null;
            if (baseIng != null) {
              notes.add('Additive $bare (related to ${baseIng.name})');
            } else {
              notes.add('Additive $bare');
            }
          }
        }

        // 2. allergens_tags / traces_tags
        for (final tag in [...offProduct.allergensTags, ...offProduct.tracesTags]) {
          final bare = _prettyTag(tag).toLowerCase();
          if (bare == norm ||
              bare.contains(norm) ||
              norm.contains(bare)) {
            matchedTags.add(tag);
            notes.add('Allergen tag: ${_prettyTag(tag)}');
          }
        }

        // 3. ingredients_analysis_tags
        if (norm.contains('palm')) {
          for (final tag in offProduct.ingredientsAnalysisTags) {
            if (tag.toLowerCase().contains('palm')) {
              matchedTags.add(tag);
              notes.add(_prettyTag(tag));
            }
          }
        }

        // 4. ingredients_tags
        for (final tag in offProduct.ingredientsTags) {
          final low = tag.toLowerCase();
          if (slug.isNotEmpty &&
              (low == 'en:$slug' || low.endsWith(':$slug') || low.contains(slug))) {
            matchedTags.add(tag);
            notes.add('Ingredient tag: ${_prettyTag(tag)}');
            break;
          }
        }
      }

      // 5. Fallback cached/online per-token OFF lookup
      final lookup = tokenLookups[norm];
      if (notes.isEmpty && lookup != null && lookup.found) {
        for (final tag in lookup.additivesTags) {
          matchedTags.add(tag);
          notes.add('Additive ${_prettyTag(tag)}');
        }
        for (final tag in lookup.allergensTags) {
          matchedTags.add(tag);
          notes.add('Allergen: ${_prettyTag(tag)}');
        }
        for (final tag in lookup.ingredientsAnalysisTags) {
          matchedTags.add(tag);
          notes.add(_prettyTag(tag));
        }
        if (notes.isEmpty && lookup.ingredientsTags.isNotEmpty) {
          matchedTags.add(lookup.ingredientsTags.first);
          notes.add('Listed in OFF: ${_prettyTag(lookup.ingredientsTags.first)}');
        }
      }

      if (notes.isNotEmpty) {
        tokenNotes.add(OffTokenNote(
          token: rawToken,
          note: notes.toSet().join(' • '),
          tags: matchedTags.toSet().toList(),
        ));
      }
    }

    return OffCrossCheck(
      novaGroup: offProduct?.novaGroup ?? existingOffData?.novaGroup,
      nutriScoreGrade:
          offProduct?.nutriscoreGrade ?? existingOffData?.nutriScoreGrade,
      additivesTags: offProduct?.additivesTags ??
          existingOffData?.additivesTags ??
          const [],
      allergensTags: offProduct?.allergensTags ??
          existingOffData?.allergensTags ??
          const [],
      tracesTags:
          offProduct?.tracesTags ?? existingOffData?.tracesTags ?? const [],
      ingredientsAnalysisTags: offProduct?.ingredientsAnalysisTags ??
          existingOffData?.ingredientsAnalysisTags ??
          const [],
      tokenNotes: tokenNotes.isNotEmpty
          ? tokenNotes
          : (existingOffData?.tokenNotes ?? const []),
    );
  }

  static String _prettyTag(String raw) {
    final colon = raw.indexOf(':');
    final s = colon >= 0 ? raw.substring(colon + 1) : raw;
    return s.replaceAll('-', ' ').trim();
  }
}

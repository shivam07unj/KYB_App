import '../engine/allergen_detector.dart';
import '../models/ingredient_model.dart';
import '../models/user_profile_model.dart';

enum RestrictionKind { allergy, intolerance, dietRestriction, avoidPreference }

enum MatchConfidence { confirmed, possible, unverified }

class RestrictionAlert {
  final RestrictionKind kind;
  final MatchConfidence confidence;
  final String restriction;
  final String matchedIngredient;
  final String explanation;

  const RestrictionAlert({
    required this.kind,
    required this.confidence,
    required this.restriction,
    required this.matchedIngredient,
    required this.explanation,
  });

  bool get isCriticalAllergy =>
      kind == RestrictionKind.allergy && confidence != MatchConfidence.unverified;
}

class AllergyCheckReport {
  final List<RestrictionAlert> alerts;
  final bool hasCriticalAllergy;
  final bool hasUncertainty;
  final String verificationNote;

  const AllergyCheckReport({
    required this.alerts,
    required this.hasCriticalAllergy,
    required this.hasUncertainty,
    required this.verificationNote,
  });
}

/// Dedicated restriction, allergy, and intolerance intelligence layer.
/// Distinguishes allergies from intolerances and personal preferences,
/// handles caffeine/lactose/gluten/peanut/soy/shellfish aliases,
/// and never claims an item is allergen-free from incomplete or visual data.
class AllergyChecker {
  static final AllergenDetector _detector = AllergenDetector();

  static const Map<String, List<String>> _intoleranceAliases = {
    'caffeine': [
      'caffeine',
      'coffee',
      'espresso',
      'americano',
      'cappuccino',
      'latte',
      'mocha',
      'tea',
      'green tea',
      'black tea',
      'matcha',
      'chai',
      'cocoa',
      'dark chocolate',
      'guarana',
      'yerba mate',
      'kola nut',
      'energy drink',
    ],
    'lactose': [
      'milk',
      'lactose',
      'cream',
      'paneer',
      'cheese',
      'curd',
      'yogurt',
      'yoghurt',
      'buttermilk',
      'lassi',
      'whey',
      'casein',
      'condensed milk',
      'milk solids',
      'khoya',
      'mawa',
      'butter',
      'ghee',
      'ice cream',
    ],
    'gluten': [
      'wheat',
      'gluten',
      'maida',
      'atta',
      'suji',
      'semolina',
      'barley',
      'rye',
      'malt',
      'couscous',
      'seitan',
      'bread',
      'roti',
      'naan',
      'paratha',
      'pasta',
      'noodles',
    ],
  };

  static AllergyCheckReport evaluate({
    required UserProfileModel profile,
    required List<IngredientModel> ingredients,
    required List<String> unknownIngredients,
    required String rawText,
    required String productName,
    required bool isMealEstimate,
  }) {
    final alerts = <RestrictionAlert>[];
    final combinedText = '$productName $rawText'.toLowerCase();
    final detected = _detector.detectDetailed(ingredients, rawText);

    // 1. Food Allergies (highest priority)
    for (final allergy in profile.allergies) {
      final norm = allergy.trim().toLowerCase();
      if (norm.isEmpty) continue;
      final group = AllergenDetector.resolveGroup(norm);
      if (group != null) {
        if (detected.contains.contains(group)) {
          final src = detected.containsSources[group] ?? group;
          alerts.add(RestrictionAlert(
            kind: RestrictionKind.allergy,
            confidence: MatchConfidence.confirmed,
            restriction: allergy,
            matchedIngredient: src,
            explanation:
                'Confirmed $allergy allergen match ($src). Avoid consuming this item.',
          ));
          continue;
        }
        if (detected.mayContain.contains(group)) {
          final src = detected.mayContainSources[group] ?? group;
          alerts.add(RestrictionAlert(
            kind: RestrictionKind.allergy,
            confidence: MatchConfidence.possible,
            restriction: allergy,
            matchedIngredient: src,
            explanation:
                'Possible $allergy trace or cross-contamination ($src). Verify packaging or kitchen preparation.',
          ));
          continue;
        }
      }

      final custom = _detector.detectCustomAllergy(norm, ingredients, combinedText);
      if (custom.inContains) {
        alerts.add(RestrictionAlert(
          kind: RestrictionKind.allergy,
          confidence: MatchConfidence.confirmed,
          restriction: allergy,
          matchedIngredient: custom.source,
          explanation:
              'Confirmed $allergy match (${custom.source}). Avoid consuming this item.',
        ));
      } else if (custom.inMayContain) {
        alerts.add(RestrictionAlert(
          kind: RestrictionKind.allergy,
          confidence: MatchConfidence.possible,
          restriction: allergy,
          matchedIngredient: custom.source,
          explanation:
              'Possible $allergy trace (${custom.source}). Exercise caution.',
        ));
      }
    }

    // 2. Food Intolerances (distinct from allergies, with contextual notes)
    for (final intol in profile.foodIntolerances) {
      final norm = intol.trim().toLowerCase();
      if (norm.isEmpty) continue;

      bool matched = false;
      for (final entry in _intoleranceAliases.entries) {
        if (norm.contains(entry.key)) {
          final hit = _findFirstTerm(entry.value, ingredients, combinedText);
          if (hit != null) {
            matched = true;
            String explanation;
            if (entry.key == 'caffeine') {
              explanation =
                  'Contains or is derived from $hit (a caffeine source). Caffeine content can vary significantly by preparation.';
            } else if (entry.key == 'lactose') {
              explanation =
                  'Contains dairy ingredient "$hit". Lactose levels vary across dairy foods (milk/paneer typically contain more than aged cheese or ghee).';
            } else {
              explanation =
                  'Contains "$hit", which may trigger your $intol intolerance.';
            }
            alerts.add(RestrictionAlert(
              kind: RestrictionKind.intolerance,
              confidence: MatchConfidence.confirmed,
              restriction: intol,
              matchedIngredient: hit,
              explanation: explanation,
            ));
          }
        }
      }

      if (!matched) {
        final custom = _detector.detectCustomAllergy(norm, ingredients, combinedText);
        if (custom.inContains) {
          alerts.add(RestrictionAlert(
            kind: RestrictionKind.intolerance,
            confidence: MatchConfidence.confirmed,
            restriction: intol,
            matchedIngredient: custom.source,
            explanation:
                'Contains "${custom.source}", which matches your $intol intolerance.',
          ));
        }
      }
    }

    // 3. Foods to Avoid (personal preference)
    for (final item in profile.foodsToAvoid) {
      final norm = item.trim().toLowerCase();
      if (norm.isEmpty) continue;
      final hit = _findFirstTerm([norm], ingredients, combinedText);
      if (hit != null) {
        alerts.add(RestrictionAlert(
          kind: RestrictionKind.avoidPreference,
          confidence: MatchConfidence.confirmed,
          restriction: item,
          matchedIngredient: hit,
          explanation:
              'Contains "$hit", which is in your personal foods-to-avoid list.',
        ));
      }
    }

    // 4. Uncertainty / Incomplete Ingredient Safety Check
    final hasUncertainty =
        ingredients.isEmpty || unknownIngredients.isNotEmpty || isMealEstimate;
    final hasUserRestrictions = profile.allergies.isNotEmpty ||
        profile.foodIntolerances.isNotEmpty ||
        profile.dietaryRestrictions.isNotEmpty;

    String verificationNote =
        'Allergen and restriction checks use the available ingredient list.';
    if (ingredients.isEmpty) {
      verificationNote =
          'Ingredient information is unavailable — this meal cannot be verified as allergen- or restriction-safe.';
      if (hasUserRestrictions) {
        alerts.add(RestrictionAlert(
          kind: RestrictionKind.allergy,
          confidence: MatchConfidence.unverified,
          restriction: 'Safety verification',
          matchedIngredient: 'Unavailable ingredients',
          explanation: verificationNote,
        ));
      }
    } else if (isMealEstimate) {
      verificationNote =
          'Based on a reference recipe estimate. Visual or recipe estimates cannot rule out hidden ingredients or cross-contamination.';
    } else if (unknownIngredients.isNotEmpty && hasUserRestrictions) {
      verificationNote =
          '${unknownIngredients.length} ingredient(s) could not be fully matched; check the label for hidden allergens or cross-contamination.';
    }

    return AllergyCheckReport(
      alerts: alerts,
      hasCriticalAllergy: alerts.any((a) => a.isCriticalAllergy),
      hasUncertainty: hasUncertainty,
      verificationNote: verificationNote,
    );
  }

  static String? _findFirstTerm(
    List<String> terms,
    List<IngredientModel> ingredients,
    String combinedText,
  ) {
    for (final term in terms) {
      final re = RegExp(r'\b' + RegExp.escape(term) + r'\b', caseSensitive: false);
      if (re.hasMatch(combinedText)) return term;
      for (final ing in ingredients) {
        if (ing.name.toLowerCase().contains(term)) return ing.name;
      }
    }
    return null;
  }
}

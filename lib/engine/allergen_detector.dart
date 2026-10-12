import '../models/ingredient_model.dart';

/// AllergenDetector
/// ────────────────
/// Cross-references both resolved ingredients and the raw fallback text
/// against a known map of common 14 allergens.
/// Returns a list of allergen category names found.

class AllergenDetector {
  static const Map<String, List<String>> _commonAllergens = {
    'milk': ['milk', 'lactose', 'dairy', 'casein', 'whey', 'lactalbumin'],
    'eggs': ['egg', 'albumin', 'lysozyme', 'mayonnaise'],
    'fish': ['fish', 'anchovy', 'sardine', 'tuna', 'cod'],
    'shellfish': ['shellfish', 'shrimp', 'prawn', 'crab', 'lobster', 'squid'],
    'tree nuts': ['almond', 'cashew', 'walnut', 'pecan', 'pistachio', 'hazelnut'],
    'peanuts': ['peanut', 'groundnut', 'arachis'],
    'wheat': ['wheat', 'gluten', 'semolina', 'spelt', 'flour treatment'],
    'soy': ['soy', 'soya', 'tofu', 'lecithin'],
    'sesame': ['sesame', 'tahini', 'til'],
    'sulphites': [
      'sulphite', 'sulfite', 'sulphur dioxide', 'e220', 'e221',
      'e222', 'e223', 'e224', 'e225', 'e226', 'e227', 'e228'
    ],
    'mustard': ['mustard'],
    'celery': ['celery', 'celeriac'],
  };

  List<String> detect(List<IngredientModel> ingredients, String rawText) {
    final rawLower = rawText.toLowerCase();
    final Set<String> detected = {};

    for (final entry in _commonAllergens.entries) {
      final category = entry.key;
      final keywords = entry.value;

      bool found = false;

      // 1. Check raw text first (regex word boundaries)
      for (final kw in keywords) {
        if (RegExp('\\b$kw\\b', caseSensitive: false).hasMatch(rawLower)) {
          found = true;
          break;
        }
      }

      // 2. Check resolved ingredients if not found yet
      if (!found) {
        for (final ing in ingredients) {
          final nameLower = ing.name.toLowerCase();
          final effectsLower = ing.effects.map((e) => e.toLowerCase()).toList();
          final aliasLower = ing.aliases.map((a) => a.toLowerCase()).toList();

          bool hasMatch = keywords.any((kw) {
            return nameLower.contains(kw) ||
                aliasLower.any((a) => a.contains(kw)) ||
                effectsLower.any((e) => e.contains(kw));
          });

          if (hasMatch) {
            found = true;
            break; // Stop checking ingredients for this category
          }
        }
      }

      if (found) {
        detected.add(category);
      }
    }

    return detected.toList();
  }
}

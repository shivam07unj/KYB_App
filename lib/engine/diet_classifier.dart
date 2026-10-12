import '../models/ingredient_model.dart';

/// DietClassifier
/// ──────────────
/// Checks ingredients and raw text against non-vegetarian and
/// non-vegan indicators to determine dietary compatibility.

class DietClassifier {
  static const List<String> _nonVegetarianIndicators = [
    'gelatin', 'lard', 'tallow', 'cochineal', 'carmine', 'e120',
    'isinglass', 'rennet', 'anchovy', 'fish sauce', 'meat', 'chicken',
    'beef', 'pork', 'shellfish', 'shrimp', 'crab', 'lobster'
  ];

  static const List<String> _nonVeganIndicators = [
    // Includes non-vegetarian, plus:
    'milk', 'lactose', 'casein', 'whey', 'egg', 'albumin',
    'honey', 'beeswax', 'e901', 'lanolin', 'e913'
  ];

  bool isVegetarian(List<IngredientModel> ingredients, String rawText) {
    return !_containsAny(_nonVegetarianIndicators, ingredients, rawText);
  }

  bool isVegan(List<IngredientModel> ingredients, String rawText) {
    if (!isVegetarian(ingredients, rawText)) return false;
    return !_containsAny(_nonVeganIndicators, ingredients, rawText);
  }

  bool _containsAny(
      List<String> indicators, List<IngredientModel> ingredients, String rawText) {
    
    final rawLower = rawText.toLowerCase();

    for (final kw in indicators) {
      if (RegExp('\\b$kw\\b', caseSensitive: false).hasMatch(rawLower)) {
        return true;
      }
    }

    for (final ing in ingredients) {
      final nameLower = ing.name.toLowerCase();
      final aliasLower = ing.aliases.map((a) => a.toLowerCase()).toList();
      final effectsLower = ing.effects.map((e) => e.toLowerCase()).toList();

      for (final kw in indicators) {
        if (nameLower.contains(kw) ||
            aliasLower.any((a) => a.contains(kw)) ||
            effectsLower.any((e) => e.contains(kw))) {
          return true;
        }
      }
    }

    return false;
  }
}

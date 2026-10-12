import 'package:flutter/material.dart';
import '../models/ingredient_model.dart';

/// NovaCalculator
/// ──────────────
/// Computes the NOVA classification (1-4) based on the presence of
/// particular ingredient types in the resolved ingredient list.
///
/// Highest matching group determines the score:
///   NOVA 4 (Ultra-processed): sweetener, flavor enhancer, color, foaming agent,
///                             flour treatment agent, glazing agent.
///   NOVA 3 (Processed): preservative, emulsifier, stabilizer.
///   NOVA 2 (Culinary ingredients): acidity regulator, mineral, vitamin.
///   NOVA 1 (Unprocessed/Minimally processed): no additives matched.

class NovaCalculator {
  static const Map<int, String> descriptions = {
    1: 'Unprocessed or minimally processed',
    2: 'Processed culinary ingredients',
    3: 'Processed food',
    4: 'Ultra-processed food product',
  };

  static const Map<int, Color> colors = {
    1: Color(0xFF4CAF50), // green
    2: Color(0xFF8BC34A), // light green
    3: Color(0xFFFFA726), // amber
    4: Color(0xFFEF5350), // red
  };

  int calculate(List<IngredientModel> ingredients) {
    if (ingredients.isEmpty) return 1;

    int highestNova = 1;

    for (final ing in ingredients) {
      final typeLower = ing.type.toLowerCase();

      // Check NOVA 4 conditions
      if (typeLower.contains('sweetener') ||
          typeLower.contains('flavor enhancer') ||
          typeLower.contains('colour') ||
          typeLower.contains('color') ||
          typeLower.contains('foaming agent') ||
          typeLower.contains('flour treatment agent') ||
          typeLower.contains('glazing agent')) {
        return 4; // Absolute maximum, can return early
      }

      // Check NOVA 3 conditions
      if (typeLower.contains('preservative') ||
          typeLower.contains('emulsifier') ||
          typeLower.contains('stabilizer') ||
          typeLower.contains('stabiliser')) {
        if (highestNova < 3) highestNova = 3;
      }

      // Check NOVA 2 conditions
      if (typeLower.contains('acidity regulator') ||
          typeLower.contains('mineral') ||
          typeLower.contains('vitamin')) {
        if (highestNova < 2) highestNova = 2;
      }
    }

    return highestNova;
  }
}

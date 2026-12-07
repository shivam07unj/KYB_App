/// DishModel
/// ─────────
/// Represents a cooked Indian dish or meal entry from `assets/data/dishes.json`.
/// Nutrient values are per-100g estimates from a reference recipe (`isEstimate == true`).
class DishModel {
  final String id;
  final String name;
  final String category;
  final List<String> aliases;
  final int typicalPortionG;
  final String ingredientsText;
  final Map<String, dynamic> nutriments;
  final bool isEstimate;
  final String source;

  const DishModel({
    required this.id,
    required this.name,
    this.category = '',
    required this.aliases,
    required this.typicalPortionG,
    required this.ingredientsText,
    required this.nutriments,
    this.isEstimate = true,
    required this.source,
  });

  factory DishModel.fromJson(Map<String, dynamic> json) {
    return DishModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      category: json['category'] as String? ?? '',
      aliases: List<String>.from(json['aliases'] as List? ?? []),
      typicalPortionG: (json['typical_portion_g'] as num?)?.toInt() ?? 200,
      ingredientsText: json['ingredients_text'] as String? ?? '',
      nutriments:
          Map<String, dynamic>.from(json['nutriments'] as Map? ?? {}),
      isEstimate: json['is_estimate'] as bool? ?? true,
      source: json['source'] as String? ?? 'approximate reference recipe',
    );
  }
}

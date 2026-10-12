/// NutritionFlag
/// ─────────────
/// Represents a traffic-light assessment of a single nutrient (per 100g).
/// WHO thresholds applied in NutritionAnalyzer.

enum NutritionSeverity { green, yellow, red }

String nutritionSeverityToString(NutritionSeverity s) {
  switch (s) {
    case NutritionSeverity.green:
      return 'green';
    case NutritionSeverity.yellow:
      return 'yellow';
    case NutritionSeverity.red:
      return 'red';
  }
}

NutritionSeverity nutritionSeverityFromString(String? raw) {
  switch (raw?.toLowerCase()) {
    case 'red':
      return NutritionSeverity.red;
    case 'yellow':
      return NutritionSeverity.yellow;
    case 'green':
    default:
      return NutritionSeverity.green;
  }
}

class NutritionFlag {
  /// Display label e.g. "Sugar", "Sodium", "Fat", "Saturated Fat"
  final String label;

  /// Value per 100g (in the unit below)
  final double value;

  /// Unit string, typically "g"
  final String unit;

  /// Traffic-light rating
  final NutritionSeverity severity;

  /// Human-readable message e.g. "High sugar content"
  final String message;

  /// Nutrient key from OpenFoodFacts nutriments map (used for lookups)
  final String nutrientKey;

  const NutritionFlag({
    required this.label,
    required this.value,
    required this.unit,
    required this.severity,
    required this.message,
    required this.nutrientKey,
  });

  factory NutritionFlag.fromJson(Map<String, dynamic> json) {
    return NutritionFlag(
      label: json['label'] as String? ?? '',
      value: (json['value'] as num?)?.toDouble() ?? 0.0,
      unit: json['unit'] as String? ?? 'g',
      severity: nutritionSeverityFromString(json['severity'] as String?),
      message: json['message'] as String? ?? '',
      nutrientKey: json['nutrientKey'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'label': label,
        'value': value,
        'unit': unit,
        'severity': nutritionSeverityToString(severity),
        'message': message,
        'nutrientKey': nutrientKey,
      };
}

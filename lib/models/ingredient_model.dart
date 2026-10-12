/// IngredientModel
/// ───────────────
/// Represents a single entry from assets/data/merged_ingredients_final.json.
/// Maps the 3-value risk system: "safe" | "caution" | "avoid"

enum RiskLevel { safe, caution, avoid }

RiskLevel riskLevelFromString(String? raw) {
  switch (raw?.toLowerCase().trim()) {
    case 'avoid':
      return RiskLevel.avoid;
    case 'caution':
      return RiskLevel.caution;
    case 'safe':
    default:
      return RiskLevel.safe;
  }
}

String riskLevelToString(RiskLevel risk) {
  switch (risk) {
    case RiskLevel.avoid:
      return 'avoid';
    case RiskLevel.caution:
      return 'caution';
    case RiskLevel.safe:
      return 'safe';
  }
}

class IngredientModel {
  final String id;
  final String name;
  final List<String> aliases;
  final String type;
  final String category;
  final RiskLevel risk;
  final String shortDesc;
  final String detailedDesc;
  final List<String> extra;
  final List<String> effects;
  final List<String> source;
  final String confidence;

  const IngredientModel({
    required this.id,
    required this.name,
    required this.aliases,
    required this.type,
    required this.category,
    required this.risk,
    required this.shortDesc,
    required this.detailedDesc,
    required this.extra,
    required this.effects,
    required this.source,
    required this.confidence,
  });

  factory IngredientModel.fromJson(Map<String, dynamic> json) {
    final description = json['description'] as Map<String, dynamic>? ?? {};

    return IngredientModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      aliases: List<String>.from(json['aliases'] as List? ?? []),
      type: json['type'] as String? ?? '',
      category: json['category'] as String? ?? '',
      risk: riskLevelFromString(json['risk'] as String?),
      shortDesc: description['short'] as String? ?? '',
      detailedDesc: description['detailed'] as String? ?? '',
      extra: List<String>.from(description['extra'] as List? ?? []),
      effects: List<String>.from(json['effects'] as List? ?? []),
      source: List<String>.from(json['source'] as List? ?? []),
      confidence: json['confidence'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'aliases': aliases,
        'type': type,
        'category': category,
        'risk': riskLevelToString(risk),
        'description': {
          'short': shortDesc,
          'detailed': detailedDesc,
          'extra': extra,
        },
        'effects': effects,
        'source': source,
        'confidence': confidence,
      };
}

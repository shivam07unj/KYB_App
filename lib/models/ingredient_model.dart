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
  final String? eNumber;
  final String? insNumber;
  final String? vegan;
  final String? vegetarian;
  final String? allergenGroup;
  final String type;
  final String category;
  final RiskLevel risk;
  final bool hasRiskRating;
  final String shortDesc;
  final String detailedDesc;
  final List<String> extra;
  final List<String> effects;
  final List<String> source;
  final String confidence;
  final List<String> tags;

  const IngredientModel({
    required this.id,
    required this.name,
    required this.aliases,
    this.eNumber,
    this.insNumber,
    this.vegan,
    this.vegetarian,
    this.allergenGroup,
    required this.type,
    required this.category,
    required this.risk,
    this.hasRiskRating = true,
    required this.shortDesc,
    required this.detailedDesc,
    required this.extra,
    required this.effects,
    required this.source,
    required this.confidence,
    this.tags = const [],
  });

  factory IngredientModel.fromJson(Map<String, dynamic> json) {
    final description = json['description'] as Map<String, dynamic>? ?? {};
    final rawRisk = json['risk'] as String?;
    final hasRating = json['has_risk_rating'] as bool? ??
        (rawRisk != null && rawRisk.trim().isNotEmpty);

    return IngredientModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      aliases: List<String>.from(json['aliases'] as List? ?? []),
      eNumber: json['e_number'] as String?,
      insNumber: json['ins_number'] as String?,
      vegan: json['vegan'] as String?,
      vegetarian: json['vegetarian'] as String?,
      allergenGroup: json['allergen_group'] as String?,
      type: json['type'] as String? ?? '',
      category: json['category'] as String? ?? '',
      risk: riskLevelFromString(rawRisk),
      hasRiskRating: hasRating,
      shortDesc: description['short'] as String? ?? '',
      detailedDesc: description['detailed'] as String? ?? '',
      extra: List<String>.from(description['extra'] as List? ?? []),
      effects: List<String>.from(json['effects'] as List? ?? []),
      source: List<String>.from(json['source'] as List? ?? []),
      confidence: json['confidence'] as String? ?? '',
      tags: List<String>.from(json['tags'] as List? ?? []),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'aliases': aliases,
        if (eNumber != null) 'e_number': eNumber,
        if (insNumber != null) 'ins_number': insNumber,
        if (vegan != null) 'vegan': vegan,
        if (vegetarian != null) 'vegetarian': vegetarian,
        if (allergenGroup != null) 'allergen_group': allergenGroup,
        'type': type,
        'category': category,
        if (hasRiskRating) 'risk': riskLevelToString(risk),
        'has_risk_rating': hasRiskRating,
        'description': {
          'short': shortDesc,
          'detailed': detailedDesc,
          'extra': extra,
        },
        'effects': effects,
        'source': source,
        'confidence': confidence,
        'tags': tags,
      };
}

import 'dart:convert';
import 'kyb_database_helper.dart';

/// IngredientLookupService
/// ───────────────────────
/// High-level service used by the rest of the app to query
/// ingredient, E-code, allergen, and nutrient threshold data.

class IngredientLookupService {
  final KYBDatabaseHelper _db = KYBDatabaseHelper.instance;

  Future<ECodeResult?> getECodeInfo(String code) async {
    final raw = await _db.lookupECode(code.trim());
    if (raw == null) return null;
    return ECodeResult.fromMap(raw);
  }

  Future<IngredientResult?> getIngredientInfo(String name) async {
    final raw = await _db.lookupIngredient(name.trim());
    if (raw == null) return null;
    return IngredientResult.fromMap(raw);
  }

  Future<List<AllergenResult>> detectAllergens(String ingredientsText) async {
    final raw = await _db.detectAllergens(ingredientsText);
    return raw.map((m) => AllergenResult.fromMap(m)).toList();
  }

  Future<List<AllergenResult>> getMatchingAllergens(
    String ingredientsText,
    List<String> userAllergenKeys,
  ) async {
    final all = await detectAllergens(ingredientsText);
    if (userAllergenKeys.isEmpty) return all;
    return all.where((a) => userAllergenKeys.contains(a.allergenKey)).toList();
  }

  Future<String?> getCachedJson(String barcode) async {
    final raw = await _db.getCachedProduct(barcode);
    return raw?['api_response'] as String?;
  }

  Future<void> cacheProduct(String barcode, Map<String, dynamic> json) async {
    final product = json['product'] as Map<String, dynamic>? ?? json;
    await _db.cacheProduct(
      barcode,
      product['product_name'] ?? '',
      product['brands'] ?? '',
      jsonEncode(json),
    );
  }

  Future<NutrientThreshold?> getThreshold(String nutrientKey) async {
    final raw = await _db.getThreshold(nutrientKey);
    if (raw == null) return null;
    return NutrientThreshold.fromMap(raw);
  }

  Future<List<NutrientThreshold>> getAllThresholds() async {
    final raw = await _db.getAllThresholds();
    return raw.map((m) => NutrientThreshold.fromMap(m)).toList();
  }

  Future<DecodedIngredientsList> decodeFullIngredientsList(
      String ingredientsText) async {
    final raw = await _db.decodeIngredientsList(ingredientsText);

    final eCodes = <ECodeResult>[];
    final ingredients = <IngredientResult>[];
    final unknown = <String>[];

    for (final item in raw) {
      switch (item['type']) {
        case 'e_code':
          eCodes.add(ECodeResult.fromMap(item['data']));
          break;
        case 'ingredient':
          ingredients.add(IngredientResult.fromMap(item['data']));
          break;
        case 'unknown':
          unknown.add(item['raw'] as String);
          break;
      }
    }

    return DecodedIngredientsList(
      eCodes: eCodes,
      ingredients: ingredients,
      unknownTerms: unknown,
    );
  }
}

// ──────────────────────────────────────────────────────────────────
//  DATA MODELS
// ──────────────────────────────────────────────────────────────────

enum RiskLevel { safe, caution, avoid }

RiskLevel riskFromString(String? s) {
  switch (s?.toUpperCase()) {
    case 'AVOID':
      return RiskLevel.avoid;
    case 'CAUTION':
      return RiskLevel.caution;
    default:
      return RiskLevel.safe;
  }
}

class ECodeResult {
  final String code;
  final String name;
  final String? alsoKnownAs;
  final String category;
  final RiskLevel riskLevel;
  final String? description;
  final String? foundIn;
  final String? bannedIn;
  final String? euStatus;
  final String? fssaiStatus;
  final String? whoStatus;
  final bool allergenFlag;
  final bool veganFlag;

  ECodeResult({
    required this.code,
    required this.name,
    this.alsoKnownAs,
    required this.category,
    required this.riskLevel,
    this.description,
    this.foundIn,
    this.bannedIn,
    this.euStatus,
    this.fssaiStatus,
    this.whoStatus,
    required this.allergenFlag,
    required this.veganFlag,
  });

  factory ECodeResult.fromMap(Map<String, dynamic> m) => ECodeResult(
        code: m['code'] ?? '',
        name: m['name'] ?? '',
        alsoKnownAs: m['also_known_as'],
        category: m['category'] ?? '',
        riskLevel: riskFromString(m['risk_level']),
        description: m['description'],
        foundIn: m['found_in'],
        bannedIn: m['banned_in'],
        euStatus: m['eu_status'],
        fssaiStatus: m['fssai_status'],
        whoStatus: m['who_status'],
        allergenFlag: (m['allergen_flag'] ?? 0) == 1,
        veganFlag: (m['vegan_flag'] ?? 1) == 1,
      );
}

class IngredientResult {
  final String rawName;
  final String displayName;
  final String category;
  final String? whatItIs;
  final String? healthImpact;
  final RiskLevel riskLevel;
  final String? concernFor;
  final String? allergenType;
  final bool isNatural;

  IngredientResult({
    required this.rawName,
    required this.displayName,
    required this.category,
    this.whatItIs,
    this.healthImpact,
    required this.riskLevel,
    this.concernFor,
    this.allergenType,
    required this.isNatural,
  });

  factory IngredientResult.fromMap(Map<String, dynamic> m) => IngredientResult(
        rawName: m['raw_name'] ?? '',
        displayName: m['display_name'] ?? '',
        category: m['category'] ?? '',
        whatItIs: m['what_it_is'],
        healthImpact: m['health_impact'],
        riskLevel: riskFromString(m['risk_level']),
        concernFor: m['concern_for'],
        allergenType: m['allergen_type'],
        isNatural: (m['is_natural'] ?? 1) == 1,
      );
}

class AllergenResult {
  final String allergenKey;
  final String displayName;
  final List<String> aliases;
  final String severity;
  final String? description;
  final bool euListed;
  final bool fssaiListed;

  AllergenResult({
    required this.allergenKey,
    required this.displayName,
    required this.aliases,
    required this.severity,
    this.description,
    required this.euListed,
    required this.fssaiListed,
  });

  factory AllergenResult.fromMap(Map<String, dynamic> m) => AllergenResult(
        allergenKey: m['allergen_key'] ?? '',
        displayName: m['display_name'] ?? '',
        aliases: (m['aliases'] as String? ?? '')
            .split(',')
            .map((s) => s.trim())
            .toList(),
        severity: m['severity'] ?? 'MODERATE',
        description: m['description'],
        euListed: (m['eu_listed'] ?? 0) == 1,
        fssaiListed: (m['fssai_listed'] ?? 0) == 1,
      );
}

class NutrientThreshold {
  final String nutrientKey;
  final String displayName;
  final String unit;
  final double? lowPer100g;
  final double? highPer100g;
  final double? dailyLimitG;
  final String? concernFor;
  final String? source;

  NutrientThreshold({
    required this.nutrientKey,
    required this.displayName,
    required this.unit,
    this.lowPer100g,
    this.highPer100g,
    this.dailyLimitG,
    this.concernFor,
    this.source,
  });

  String classify(double value) {
    if (highPer100g != null && value > highPer100g!) return 'HIGH';
    if (lowPer100g != null && value < lowPer100g!) return 'LOW';
    return 'MODERATE';
  }

  factory NutrientThreshold.fromMap(Map<String, dynamic> m) => NutrientThreshold(
        nutrientKey: m['nutrient_key'] ?? '',
        displayName: m['display_name'] ?? '',
        unit: m['unit'] ?? 'g',
        lowPer100g: m['low_per_100g'] != null
            ? (m['low_per_100g'] as num).toDouble()
            : null,
        highPer100g: m['high_per_100g'] != null
            ? (m['high_per_100g'] as num).toDouble()
            : null,
        dailyLimitG: m['daily_limit_g'] != null
            ? (m['daily_limit_g'] as num).toDouble()
            : null,
        concernFor: m['concern_for'],
        source: m['source'],
      );
}

class DecodedIngredientsList {
  final List<ECodeResult> eCodes;
  final List<IngredientResult> ingredients;
  final List<String> unknownTerms;

  DecodedIngredientsList({
    required this.eCodes,
    required this.ingredients,
    required this.unknownTerms,
  });

  RiskLevel get overallRisk {
    final allRisks = [
      ...eCodes.map((e) => e.riskLevel),
      ...ingredients.map((i) => i.riskLevel),
    ];
    if (allRisks.contains(RiskLevel.avoid)) return RiskLevel.avoid;
    if (allRisks.contains(RiskLevel.caution)) return RiskLevel.caution;
    return RiskLevel.safe;
  }

  int get avoidCount => [
        ...eCodes.where((e) => e.riskLevel == RiskLevel.avoid),
        ...ingredients.where((i) => i.riskLevel == RiskLevel.avoid),
      ].length;

  int get cautionCount => [
        ...eCodes.where((e) => e.riskLevel == RiskLevel.caution),
        ...ingredients.where((i) => i.riskLevel == RiskLevel.caution),
      ].length;

  List<String> get allergens => ingredients
      .where((i) => i.allergenType != null)
      .map((i) => i.allergenType!)
      .toSet()
      .toList();
}

// ──────────────────────────────────────────────────────────────────
//  USER HEALTH PROFILE MODEL
// ──────────────────────────────────────────────────────────────────

class UserHealthProfile {
  final String userId;
  final List<String> conditions; // ['diabetic', 'hypertensive', 'obese']
  final List<String> allergens; // ['gluten', 'dairy', 'peanuts']
  final String? dietaryPreference; // 'vegan', 'vegetarian', null

  const UserHealthProfile({
    required this.userId,
    required this.conditions,
    required this.allergens,
    this.dietaryPreference,
  });
}

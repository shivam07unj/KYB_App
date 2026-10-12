import 'dart:async';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class KYBDatabaseHelper {
  static final KYBDatabaseHelper instance = KYBDatabaseHelper._init();
  static Database? _database;

  KYBDatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('kyb_ingredients.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
    );
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE e_codes (
        id              INTEGER PRIMARY KEY AUTOINCREMENT,
        code            TEXT NOT NULL UNIQUE,
        name            TEXT NOT NULL,
        also_known_as   TEXT,
        category        TEXT NOT NULL,
        risk_level      TEXT NOT NULL,
        description     TEXT,
        found_in        TEXT,
        banned_in       TEXT,
        eu_status       TEXT,
        fssai_status    TEXT,
        who_status      TEXT,
        allergen_flag   INTEGER DEFAULT 0,
        vegan_flag      INTEGER DEFAULT 1,
        created_at      TEXT DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE ingredients (
        id              INTEGER PRIMARY KEY AUTOINCREMENT,
        raw_name        TEXT NOT NULL UNIQUE,
        display_name    TEXT NOT NULL,
        category        TEXT NOT NULL,
        what_it_is      TEXT,
        health_impact   TEXT,
        risk_level      TEXT NOT NULL DEFAULT 'SAFE',
        concern_for     TEXT,
        allergen_type   TEXT,
        is_natural      INTEGER DEFAULT 1,
        created_at      TEXT DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE nutrient_thresholds (
        id              INTEGER PRIMARY KEY AUTOINCREMENT,
        nutrient_key    TEXT NOT NULL,
        display_name    TEXT NOT NULL,
        unit            TEXT NOT NULL,
        low_per_100g    REAL,
        high_per_100g   REAL,
        daily_limit_g   REAL,
        concern_for     TEXT,
        source          TEXT,
        updated_at      TEXT DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE allergens (
        id              INTEGER PRIMARY KEY AUTOINCREMENT,
        allergen_key    TEXT NOT NULL UNIQUE,
        display_name    TEXT NOT NULL,
        aliases         TEXT,
        severity        TEXT NOT NULL,
        description     TEXT,
        eu_listed       INTEGER DEFAULT 0,
        fssai_listed    INTEGER DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE scan_cache (
        id              INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode         TEXT NOT NULL UNIQUE,
        product_name    TEXT,
        brand           TEXT,
        api_response    TEXT,
        analyzed_at     TEXT DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('CREATE INDEX idx_ecodes_code ON e_codes(code)');
    await db.execute('CREATE INDEX idx_ingredients_raw ON ingredients(raw_name)');
    await db.execute('CREATE INDEX idx_nutrient_key ON nutrient_thresholds(nutrient_key)');
    await db.execute('CREATE INDEX idx_allergen_key ON allergens(allergen_key)');
    await db.execute('CREATE INDEX idx_scan_cache_barcode ON scan_cache(barcode)');

    await _seedECodes(db);
    await _seedIngredients(db);
    await _seedNutrientThresholds(db);
    await _seedAllergens(db);
  }

  // ──────────────────────────────────────────────────────────────
  //  SEED: E-CODES  (WHO / EU / FSSAI sourced)
  // ──────────────────────────────────────────────────────────────
  Future _seedECodes(Database db) async {
    final List<Map<String, dynamic>> eCodes = [
      // Preservatives
      {
        'code': 'E200', 'name': 'Sorbic Acid', 'category': 'Preservative',
        'risk_level': 'SAFE', 'description': 'Prevents mould and yeast growth in food.',
        'found_in': 'Cheese, wine, dried fruits', 'eu_status': 'Approved',
        'fssai_status': 'Approved', 'who_status': 'Acceptable',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E202', 'name': 'Potassium Sorbate', 'category': 'Preservative',
        'risk_level': 'SAFE', 'description': 'Common preservative in packaged foods.',
        'found_in': 'Bread, cheese, beverages', 'eu_status': 'Approved',
        'fssai_status': 'Approved', 'who_status': 'Acceptable',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E210', 'name': 'Benzoic Acid', 'category': 'Preservative',
        'risk_level': 'CAUTION',
        'description': 'Can form benzene (carcinogen) when combined with Vitamin C (E300).',
        'found_in': 'Soft drinks, pickles, fruit juices',
        'eu_status': 'Restricted', 'fssai_status': 'Restricted', 'who_status': 'Under review',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E211', 'name': 'Sodium Benzoate', 'category': 'Preservative',
        'risk_level': 'CAUTION',
        'description': 'Linked to hyperactivity in children when combined with artificial colours.',
        'found_in': 'Fizzy drinks, sauces, condiments',
        'eu_status': 'Restricted', 'fssai_status': 'Approved', 'who_status': 'Under review',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E220', 'name': 'Sulphur Dioxide', 'category': 'Preservative',
        'risk_level': 'CAUTION',
        'description': 'Can trigger asthma attacks in sensitive individuals.',
        'found_in': 'Dried fruits, wine, beer',
        'eu_status': 'Approved', 'fssai_status': 'Approved', 'who_status': 'Acceptable with limits',
        'allergen_flag': 1, 'vegan_flag': 1,
      },
      {
        'code': 'E250', 'name': 'Sodium Nitrite', 'category': 'Preservative',
        'risk_level': 'AVOID',
        'description': 'Can form nitrosamines (carcinogens) in the body. Linked to colorectal cancer risk.',
        'found_in': 'Cured meats, sausages, ham, bacon',
        'eu_status': 'Restricted', 'fssai_status': 'Restricted', 'who_status': 'Not recommended',
        'allergen_flag': 0, 'vegan_flag': 0,
      },
      {
        'code': 'E251', 'name': 'Sodium Nitrate', 'category': 'Preservative',
        'risk_level': 'AVOID',
        'description': 'Linked to cancer risk, particularly in processed meats.',
        'found_in': 'Processed meats, some cheeses',
        'eu_status': 'Restricted', 'fssai_status': 'Restricted', 'who_status': 'Not recommended',
        'allergen_flag': 0, 'vegan_flag': 0,
      },
      // Colours / Dyes
      {
        'code': 'E102', 'name': 'Tartrazine', 'also_known_as': 'Yellow 5, FD&C Yellow 5',
        'category': 'Colour', 'risk_level': 'CAUTION',
        'description': 'Artificial yellow dye linked to hyperactivity in children. Banned in some countries.',
        'found_in': 'Sweets, soft drinks, cereals, snacks',
        'banned_in': 'Norway, Austria',
        'eu_status': 'Warning label required', 'fssai_status': 'Approved', 'who_status': 'Under review',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E110', 'name': 'Sunset Yellow FCF', 'also_known_as': 'Yellow 6, Orange Yellow S',
        'category': 'Colour', 'risk_level': 'CAUTION',
        'description': 'Artificial orange-yellow dye. Associated with hyperactivity in children.',
        'found_in': 'Sweets, cereals, soft drinks, jams',
        'banned_in': 'Norway, Finland',
        'eu_status': 'Warning label required', 'fssai_status': 'Approved', 'who_status': 'Under review',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E129', 'name': 'Allura Red AC', 'also_known_as': 'Red 40, FD&C Red 40',
        'category': 'Colour', 'risk_level': 'CAUTION',
        'description': 'Artificial red dye. Part of Southampton 6 linked to hyperactivity.',
        'found_in': 'Sweets, drinks, cereals, sauces',
        'banned_in': 'Denmark, Belgium, France, Switzerland',
        'eu_status': 'Warning label required', 'fssai_status': 'Approved', 'who_status': 'Under review',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E133', 'name': 'Brilliant Blue FCF', 'also_known_as': 'Blue 1, FD&C Blue 1',
        'category': 'Colour', 'risk_level': 'CAUTION',
        'description': 'Artificial blue dye. Banned in several European countries.',
        'found_in': 'Sweets, ice cream, drinks',
        'banned_in': 'Belgium, France, Germany, Switzerland, Sweden',
        'eu_status': 'Restricted', 'fssai_status': 'Approved', 'who_status': 'Under review',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      // Sweeteners
      {
        'code': 'E951', 'name': 'Aspartame', 'also_known_as': 'NutraSweet, Equal',
        'category': 'Sweetener', 'risk_level': 'CAUTION',
        'description': 'Artificial sweetener. Classified as "possibly carcinogenic to humans" (Group 2B) by WHO IARC 2023. Unsafe for people with phenylketonuria (PKU).',
        'found_in': 'Diet drinks, sugar-free products, chewing gum, yoghurt',
        'eu_status': 'Approved with ADI limit', 'fssai_status': 'Approved', 'who_status': 'Under review',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E950', 'name': 'Acesulfame Potassium', 'also_known_as': 'Ace-K, Sweet One',
        'category': 'Sweetener', 'risk_level': 'CAUTION',
        'description': 'Artificial sweetener. Some animal studies suggest potential metabolic effects.',
        'found_in': 'Diet drinks, sugar-free products, baked goods',
        'eu_status': 'Approved', 'fssai_status': 'Approved', 'who_status': 'Acceptable',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E954', 'name': 'Saccharin', 'also_known_as': 'Sweet and Low',
        'category': 'Sweetener', 'risk_level': 'CAUTION',
        'description': 'Oldest artificial sweetener. Some health concerns remain.',
        'found_in': 'Diet sodas, sweetener packets, some medicines',
        'eu_status': 'Approved', 'fssai_status': 'Approved', 'who_status': 'Acceptable',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E960', 'name': 'Steviol Glycosides', 'also_known_as': 'Stevia',
        'category': 'Sweetener', 'risk_level': 'SAFE',
        'description': 'Natural sweetener derived from the Stevia plant. Generally considered safe.',
        'found_in': 'Low-calorie drinks, yoghurts, health products',
        'eu_status': 'Approved', 'fssai_status': 'Approved', 'who_status': 'Acceptable',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      // Flavour Enhancers
      {
        'code': 'E621', 'name': 'Monosodium Glutamate', 'also_known_as': 'MSG, Ajinomoto',
        'category': 'Flavour Enhancer', 'risk_level': 'CAUTION',
        'description': 'Flavour enhancer. Very high in sodium — concern for hypertension patients.',
        'found_in': 'Instant noodles, chips, Chinese food, processed meats',
        'eu_status': 'Approved', 'fssai_status': 'Approved', 'who_status': 'Acceptable',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E627', 'name': 'Disodium Guanylate', 'also_known_as': 'GMP',
        'category': 'Flavour Enhancer', 'risk_level': 'CAUTION',
        'description': 'Often used with MSG to boost umami. Not suitable for gout patients.',
        'found_in': 'Snacks, instant noodles, soups',
        'eu_status': 'Approved', 'fssai_status': 'Approved', 'who_status': 'Acceptable',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      // Antioxidants
      {
        'code': 'E320', 'name': 'Butylated Hydroxyanisole', 'also_known_as': 'BHA',
        'category': 'Antioxidant', 'risk_level': 'AVOID',
        'description': 'Synthetic antioxidant. Listed as possibly carcinogenic (Group 2B) by IARC. Banned in Japan.',
        'found_in': 'Crisps, cereal, chewing gum, butter',
        'banned_in': 'Japan',
        'eu_status': 'Restricted', 'fssai_status': 'Approved', 'who_status': 'Not recommended',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E321', 'name': 'Butylated Hydroxytoluene', 'also_known_as': 'BHT',
        'category': 'Antioxidant', 'risk_level': 'CAUTION',
        'description': 'Synthetic antioxidant used to prevent rancidity. Some evidence of hormonal disruption.',
        'found_in': 'Cereals, oils, packaged snacks',
        'eu_status': 'Restricted', 'fssai_status': 'Approved', 'who_status': 'Under review',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E300', 'name': 'Ascorbic Acid', 'also_known_as': 'Vitamin C',
        'category': 'Antioxidant', 'risk_level': 'SAFE',
        'description': 'Natural antioxidant and essential vitamin. Widely considered safe.',
        'found_in': 'Juices, cereals, processed meats',
        'eu_status': 'Approved', 'fssai_status': 'Approved', 'who_status': 'Acceptable',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      // Emulsifiers
      {
        'code': 'E322', 'name': 'Lecithin', 'also_known_as': 'Soy Lecithin',
        'category': 'Emulsifier', 'risk_level': 'SAFE',
        'description': 'Natural emulsifier derived from soy, sunflower, or eggs. Generally safe.',
        'found_in': 'Chocolate, baked goods, margarine',
        'eu_status': 'Approved', 'fssai_status': 'Approved', 'who_status': 'Acceptable',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E471', 'name': 'Mono and Diglycerides of Fatty Acids',
        'category': 'Emulsifier', 'risk_level': 'CAUTION',
        'description': 'Can be derived from animal fats (not vegan). Recent studies link high consumption to cardiovascular risk.',
        'found_in': 'Bread, margarine, ice cream, biscuits',
        'eu_status': 'Approved', 'fssai_status': 'Approved', 'who_status': 'Under review',
        'allergen_flag': 0, 'vegan_flag': 0,
      },
      // Thickeners
      {
        'code': 'E412', 'name': 'Guar Gum', 'category': 'Thickener',
        'risk_level': 'SAFE',
        'description': 'Natural thickener from guar beans. Can cause digestive issues in large amounts.',
        'found_in': 'Ice cream, sauces, soups',
        'eu_status': 'Approved', 'fssai_status': 'Approved', 'who_status': 'Acceptable',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E415', 'name': 'Xanthan Gum', 'category': 'Thickener',
        'risk_level': 'SAFE',
        'description': 'Fermentation-derived thickener. Generally safe.',
        'found_in': 'Gluten-free products, sauces, dressings',
        'eu_status': 'Approved', 'fssai_status': 'Approved', 'who_status': 'Acceptable',
        'allergen_flag': 0, 'vegan_flag': 1,
      },
      {
        'code': 'E407', 'name': 'Carrageenan', 'also_known_as': 'Irish Moss',
        'category': 'Thickener', 'risk_level': 'CAUTION',
        'description': 'Derived from seaweed. Some studies link to gut inflammation.',
        'found_in': 'Dairy alternatives, infant formula, chocolate milk',
        'eu_status': 'Approved (banned in infant formula)', 'fssai_status': 'Approved',
        'who_status': 'Under review', 'allergen_flag': 0, 'vegan_flag': 1,
      },
    ];

    for (final e in eCodes) {
      await db.insert('e_codes', e, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  // ──────────────────────────────────────────────────────────────
  //  SEED: INGREDIENTS
  // ──────────────────────────────────────────────────────────────
  Future _seedIngredients(Database db) async {
    final List<Map<String, dynamic>> ingredients = [
      {
        'raw_name': 'high fructose corn syrup', 'display_name': 'High Fructose Corn Syrup',
        'category': 'Sugar', 'what_it_is': 'Liquid sweetener made from processed corn starch.',
        'health_impact': 'Strongly linked to obesity, type 2 diabetes, and fatty liver disease.',
        'risk_level': 'AVOID', 'concern_for': 'Diabetic,Obese', 'is_natural': 0,
      },
      {
        'raw_name': 'glucose-fructose syrup', 'display_name': 'Glucose-Fructose Syrup',
        'category': 'Sugar', 'what_it_is': 'European name for high fructose corn syrup.',
        'health_impact': 'Same risks as HFCS — linked to metabolic disorders and obesity.',
        'risk_level': 'AVOID', 'concern_for': 'Diabetic,Obese', 'is_natural': 0,
      },
      {
        'raw_name': 'maltodextrin', 'display_name': 'Maltodextrin',
        'category': 'Sugar', 'what_it_is': 'Processed starch used as a filler or thickener.',
        'health_impact': 'Very high glycaemic index — spikes blood sugar rapidly.',
        'risk_level': 'CAUTION', 'concern_for': 'Diabetic', 'is_natural': 0,
      },
      {
        'raw_name': 'dextrose', 'display_name': 'Dextrose (Glucose)',
        'category': 'Sugar', 'what_it_is': 'Simple sugar derived from corn or wheat.',
        'health_impact': 'Pure glucose — rapidly raises blood sugar levels.',
        'risk_level': 'CAUTION', 'concern_for': 'Diabetic,Obese', 'is_natural': 0,
      },
      {
        'raw_name': 'partially hydrogenated oil', 'display_name': 'Partially Hydrogenated Oil',
        'category': 'Fat', 'what_it_is': 'Artificially processed vegetable oil containing trans fats.',
        'health_impact': 'Trans fats significantly raise LDL (bad) cholesterol. Major cardiovascular risk.',
        'risk_level': 'AVOID', 'concern_for': 'Hypertensive,Obese', 'is_natural': 0,
      },
      {
        'raw_name': 'hydrogenated vegetable oil', 'display_name': 'Hydrogenated Vegetable Oil',
        'category': 'Fat', 'what_it_is': 'Vegetable oil processed with hydrogen — contains trans fats.',
        'health_impact': 'Same risks as partially hydrogenated oil. Associated with heart disease.',
        'risk_level': 'AVOID', 'concern_for': 'Hypertensive,Obese', 'is_natural': 0,
      },
      {
        'raw_name': 'palm oil', 'display_name': 'Palm Oil',
        'category': 'Fat', 'what_it_is': 'Oil extracted from the palm fruit.',
        'health_impact': 'High in saturated fat — raises LDL cholesterol.',
        'risk_level': 'CAUTION', 'concern_for': 'Hypertensive,Obese', 'is_natural': 1,
      },
      {
        'raw_name': 'interesterified fat', 'display_name': 'Interesterified Fat',
        'category': 'Fat', 'what_it_is': 'Chemically modified fat used as a trans fat replacement.',
        'health_impact': 'Emerging evidence links it to raised blood sugar and lowered HDL cholesterol.',
        'risk_level': 'CAUTION', 'concern_for': 'Diabetic,Hypertensive', 'is_natural': 0,
      },
      {
        'raw_name': 'monosodium glutamate', 'display_name': 'Monosodium Glutamate (MSG)',
        'category': 'Sodium', 'what_it_is': 'Sodium salt of glutamic acid used as a flavour enhancer.',
        'health_impact': 'Very high sodium content. Major concern for blood pressure patients.',
        'risk_level': 'CAUTION', 'concern_for': 'Hypertensive', 'is_natural': 0,
      },
      {
        'raw_name': 'sodium chloride', 'display_name': 'Salt (Sodium Chloride)',
        'category': 'Sodium', 'what_it_is': 'Common table salt.',
        'health_impact': 'Excess sodium raises blood pressure. WHO recommends less than 5g per day.',
        'risk_level': 'CAUTION', 'concern_for': 'Hypertensive', 'is_natural': 1,
      },
      {
        'raw_name': 'gluten', 'display_name': 'Gluten',
        'category': 'Allergen', 'what_it_is': 'Protein found in wheat, barley, and rye.',
        'health_impact': 'Causes serious intestinal damage in celiac disease.',
        'risk_level': 'CAUTION', 'concern_for': 'Gluten-sensitive', 'allergen_type': 'gluten', 'is_natural': 1,
      },
      {
        'raw_name': 'wheat flour', 'display_name': 'Wheat Flour',
        'category': 'Allergen', 'what_it_is': 'Ground wheat grain — contains gluten.',
        'health_impact': 'Contains gluten. Refined wheat flour also causes blood sugar spikes.',
        'risk_level': 'CAUTION', 'concern_for': 'Gluten-sensitive,Diabetic', 'allergen_type': 'gluten', 'is_natural': 1,
      },
      {
        'raw_name': 'milk solids', 'display_name': 'Milk Solids',
        'category': 'Allergen', 'what_it_is': 'Dried dairy product containing lactose and casein.',
        'health_impact': 'Contains lactose and dairy proteins.',
        'risk_level': 'CAUTION', 'concern_for': 'Dairy-allergic', 'allergen_type': 'dairy', 'is_natural': 1,
      },
      {
        'raw_name': 'skimmed milk powder', 'display_name': 'Skimmed Milk Powder',
        'category': 'Allergen', 'what_it_is': 'Dehydrated skim milk.',
        'health_impact': 'Dairy allergen. Lower fat but still contains lactose and milk proteins.',
        'risk_level': 'CAUTION', 'concern_for': 'Dairy-allergic', 'allergen_type': 'dairy', 'is_natural': 1,
      },
      {
        'raw_name': 'sodium benzoate', 'display_name': 'Sodium Benzoate',
        'category': 'Preservative', 'what_it_is': 'Chemical preservative (E211).',
        'health_impact': 'Can form benzene when combined with vitamin C. Linked to hyperactivity in children.',
        'risk_level': 'CAUTION', 'concern_for': 'Children', 'is_natural': 0,
      },
      {
        'raw_name': 'carrageenan', 'display_name': 'Carrageenan',
        'category': 'Thickener', 'what_it_is': 'Seaweed-derived thickener (E407).',
        'health_impact': 'Some studies suggest it promotes gut inflammation.',
        'risk_level': 'CAUTION', 'concern_for': 'All', 'is_natural': 1,
      },
      {
        'raw_name': 'artificial flavour', 'display_name': 'Artificial Flavour',
        'category': 'Additive', 'what_it_is': 'Synthetic chemical compound to mimic natural flavours.',
        'health_impact': 'Typically safe in regulated amounts but lacks nutritional value.',
        'risk_level': 'CAUTION', 'concern_for': 'All', 'is_natural': 0,
      },
      {
        'raw_name': 'natural flavour', 'display_name': 'Natural Flavour',
        'category': 'Additive', 'what_it_is': 'Flavouring derived from a natural source.',
        'health_impact': 'Generally safe.',
        'risk_level': 'SAFE', 'concern_for': 'None', 'is_natural': 1,
      },
    ];

    for (final ing in ingredients) {
      await db.insert('ingredients', ing, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  // ──────────────────────────────────────────────────────────────
  //  SEED: NUTRIENT THRESHOLDS  (WHO / FSSAI / EU sourced)
  // ──────────────────────────────────────────────────────────────
  Future _seedNutrientThresholds(Database db) async {
    final List<Map<String, dynamic>> thresholds = [
      {
        'nutrient_key': 'sugars_100g', 'display_name': 'Sugar',
        'unit': 'g', 'low_per_100g': 5.0, 'high_per_100g': 22.5,
        'daily_limit_g': 25.0, 'concern_for': 'Diabetic,Obese',
        'source': 'WHO (2015 Sugar Guidelines)',
      },
      {
        'nutrient_key': 'fat_100g', 'display_name': 'Total Fat',
        'unit': 'g', 'low_per_100g': 3.0, 'high_per_100g': 17.5,
        'daily_limit_g': 70.0, 'concern_for': 'Obese',
        'source': 'FSSAI / EU Traffic Light',
      },
      {
        'nutrient_key': 'saturated-fat_100g', 'display_name': 'Saturated Fat',
        'unit': 'g', 'low_per_100g': 1.5, 'high_per_100g': 5.0,
        'daily_limit_g': 20.0, 'concern_for': 'Hypertensive,Obese',
        'source': 'WHO / FSSAI',
      },
      {
        'nutrient_key': 'salt_100g', 'display_name': 'Salt',
        'unit': 'g', 'low_per_100g': 0.3, 'high_per_100g': 1.5,
        'daily_limit_g': 5.0, 'concern_for': 'Hypertensive',
        'source': 'WHO Global Action Plan 2013',
      },
      {
        'nutrient_key': 'sodium_100g', 'display_name': 'Sodium',
        'unit': 'mg', 'low_per_100g': 120.0, 'high_per_100g': 600.0,
        'daily_limit_g': 2000.0, 'concern_for': 'Hypertensive',
        'source': 'WHO Global Action Plan 2013',
      },
      {
        'nutrient_key': 'energy-kcal_100g', 'display_name': 'Calories',
        'unit': 'kcal', 'low_per_100g': 40.0, 'high_per_100g': 400.0,
        'daily_limit_g': 2000.0, 'concern_for': 'Obese',
        'source': 'FSSAI / WHO',
      },
      {
        'nutrient_key': 'fiber_100g', 'display_name': 'Dietary Fibre',
        'unit': 'g', 'low_per_100g': 3.0, 'high_per_100g': null,
        'daily_limit_g': 30.0, 'concern_for': 'All',
        'source': 'FSSAI / WHO (beneficial)',
      },
      {
        'nutrient_key': 'proteins_100g', 'display_name': 'Protein',
        'unit': 'g', 'low_per_100g': 5.0, 'high_per_100g': null,
        'daily_limit_g': 50.0, 'concern_for': 'All',
        'source': 'FSSAI / WHO (beneficial)',
      },
      {
        'nutrient_key': 'trans-fat_100g', 'display_name': 'Trans Fat',
        'unit': 'g', 'low_per_100g': 0.0, 'high_per_100g': 0.5,
        'daily_limit_g': 2.0, 'concern_for': 'Hypertensive,Obese',
        'source': 'WHO REPLACE initiative',
      },
      {
        'nutrient_key': 'cholesterol_100g', 'display_name': 'Cholesterol',
        'unit': 'mg', 'low_per_100g': 20.0, 'high_per_100g': 95.0,
        'daily_limit_g': 300.0, 'concern_for': 'Hypertensive',
        'source': 'FSSAI',
      },
    ];

    for (final t in thresholds) {
      await db.insert('nutrient_thresholds', t, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  // ──────────────────────────────────────────────────────────────
  //  SEED: ALLERGENS  (EU 14 major + FSSAI)
  // ──────────────────────────────────────────────────────────────
  Future _seedAllergens(Database db) async {
    final List<Map<String, dynamic>> allergens = [
      {
        'allergen_key': 'gluten',
        'display_name': 'Gluten (Wheat, Barley, Rye, Oats)',
        'aliases': 'wheat,barley,rye,oats,spelt,kamut,wheat flour,semolina,wheat starch',
        'severity': 'HIGH',
        'description': 'Causes coeliac disease and gluten sensitivity.',
        'eu_listed': 1, 'fssai_listed': 1,
      },
      {
        'allergen_key': 'dairy',
        'display_name': 'Milk / Dairy',
        'aliases': 'milk,cream,butter,cheese,lactose,casein,whey,skimmed milk,milk solids,milk powder',
        'severity': 'HIGH',
        'description': 'Contains lactose and dairy proteins.',
        'eu_listed': 1, 'fssai_listed': 1,
      },
      {
        'allergen_key': 'eggs',
        'display_name': 'Eggs',
        'aliases': 'egg,egg white,egg yolk,albumin,ovomucin,lysozyme',
        'severity': 'HIGH',
        'description': 'Common allergen found in baked goods, mayonnaise, and pasta.',
        'eu_listed': 1, 'fssai_listed': 1,
      },
      {
        'allergen_key': 'peanuts',
        'display_name': 'Peanuts (Groundnuts)',
        'aliases': 'peanut,groundnut,monkey nut,peanut butter,peanut oil',
        'severity': 'HIGH',
        'description': 'One of the most common and severe food allergies. Can cause anaphylaxis.',
        'eu_listed': 1, 'fssai_listed': 1,
      },
      {
        'allergen_key': 'tree_nuts',
        'display_name': 'Tree Nuts',
        'aliases': 'almonds,cashews,walnuts,pistachios,pecans,hazelnuts,brazil nuts,macadamia,pine nuts',
        'severity': 'HIGH',
        'description': 'Includes almonds, cashews, walnuts, etc.',
        'eu_listed': 1, 'fssai_listed': 1,
      },
      {
        'allergen_key': 'soy',
        'display_name': 'Soy / Soya',
        'aliases': 'soy,soya,soybean,soy protein,soy lecithin,tofu,miso,edamame',
        'severity': 'HIGH',
        'description': 'Found in many processed foods. Common allergy especially in children.',
        'eu_listed': 1, 'fssai_listed': 1,
      },
      {
        'allergen_key': 'fish',
        'display_name': 'Fish',
        'aliases': 'fish,anchovy,cod,salmon,tuna,mackerel,fish sauce,fish stock',
        'severity': 'HIGH',
        'description': 'Fish allergy can cause severe reactions.',
        'eu_listed': 1, 'fssai_listed': 1,
      },
      {
        'allergen_key': 'shellfish',
        'display_name': 'Shellfish / Crustaceans',
        'aliases': 'shrimp,prawn,crab,lobster,crayfish,crustacean,shellfish',
        'severity': 'HIGH',
        'description': 'One of the most common causes of adult-onset food allergy.',
        'eu_listed': 1, 'fssai_listed': 1,
      },
      {
        'allergen_key': 'sesame',
        'display_name': 'Sesame Seeds',
        'aliases': 'sesame,sesame seed,tahini,sesame oil,til,gingelly',
        'severity': 'HIGH',
        'description': 'Growing recognition as a major allergen.',
        'eu_listed': 1, 'fssai_listed': 1,
      },
      {
        'allergen_key': 'mustard',
        'display_name': 'Mustard',
        'aliases': 'mustard,mustard seed,mustard powder,mustard oil,mustard leaves',
        'severity': 'MODERATE',
        'description': 'Common in sauces, condiments, and Indian food.',
        'eu_listed': 1, 'fssai_listed': 1,
      },
      {
        'allergen_key': 'sulphites',
        'display_name': 'Sulphur Dioxide / Sulphites',
        'aliases': 'sulphites,sulphur dioxide,sodium bisulphite,potassium metabisulphite,E220,E221,E222,E223,E224',
        'severity': 'HIGH',
        'description': 'Can trigger asthma and severe reactions in sensitive individuals.',
        'eu_listed': 1, 'fssai_listed': 1,
      },
    ];

    for (final a in allergens) {
      await db.insert('allergens', a, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  // ──────────────────────────────────────────────────────────────
  //  PUBLIC QUERY METHODS
  // ──────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> lookupECode(String code) async {
    final db = await database;
    final result = await db.query('e_codes',
        where: 'UPPER(code) = UPPER(?)', whereArgs: [code], limit: 1);
    return result.isNotEmpty ? result.first : null;
  }

  Future<Map<String, dynamic>?> lookupIngredient(String rawName) async {
    final db = await database;
    final result = await db.query('ingredients',
        where: 'LOWER(raw_name) LIKE LOWER(?)',
        whereArgs: ['%${rawName.trim()}%'], limit: 1);
    return result.isNotEmpty ? result.first : null;
  }

  Future<List<Map<String, dynamic>>> getAllThresholds() async {
    final db = await database;
    return await db.query('nutrient_thresholds');
  }

  Future<Map<String, dynamic>?> getThreshold(String nutrientKey) async {
    final db = await database;
    final result = await db.query('nutrient_thresholds',
        where: 'nutrient_key = ?', whereArgs: [nutrientKey], limit: 1);
    return result.isNotEmpty ? result.first : null;
  }

  Future<List<Map<String, dynamic>>> detectAllergens(String ingredientText) async {
    final db = await database;
    final all = await db.query('allergens');
    final lower = ingredientText.toLowerCase();
    return all.where((allergen) {
      final aliases = (allergen['aliases'] as String? ?? '').split(',');
      return aliases.any((a) => lower.contains(a.trim().toLowerCase()));
    }).toList();
  }

  Future<void> cacheProduct(String barcode, String productName, String brand, String apiResponse) async {
    final db = await database;
    await db.insert('scan_cache', {
      'barcode': barcode,
      'product_name': productName,
      'brand': brand,
      'api_response': apiResponse,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, dynamic>?> getCachedProduct(String barcode) async {
    final db = await database;
    final result = await db.query('scan_cache',
        where: 'barcode = ?', whereArgs: [barcode], limit: 1);
    return result.isNotEmpty ? result.first : null;
  }

  Future<List<Map<String, dynamic>>> decodeIngredientsList(String ingredientsText) async {
    final parts = ingredientsText.split(RegExp(r'[,;]'));
    final results = <Map<String, dynamic>>[];

    for (final part in parts) {
      final cleaned = part.trim().replaceAll(RegExp(r'[\(\)]'), '');
      if (cleaned.isEmpty) continue;

      final eCodeMatch = RegExp(r'E\d{3,4}[a-z]?', caseSensitive: false).firstMatch(cleaned);
      if (eCodeMatch != null) {
        final eData = await lookupECode(eCodeMatch.group(0)!);
        if (eData != null) {
          results.add({'type': 'e_code', 'raw': cleaned, 'data': eData});
          continue;
        }
      }

      final ingData = await lookupIngredient(cleaned);
      if (ingData != null) {
        results.add({'type': 'ingredient', 'raw': cleaned, 'data': ingData});
      } else {
        results.add({'type': 'unknown', 'raw': cleaned, 'data': null});
      }
    }
    return results;
  }

  Future close() async {
    final db = await database;
    db.close();
  }
}

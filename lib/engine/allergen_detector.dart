import '../models/ingredient_model.dart';

/// Structured result of allergen detection across raw label text and
/// parsed ingredients, separating definite presence (`contains`) from
/// cross-contamination advisories (`mayContain`).
class AllergenDetectionResult {
  final Set<String> contains;
  final Set<String> mayContain;
  final Map<String, String> containsSources;
  final Map<String, String> mayContainSources;

  const AllergenDetectionResult({
    required this.contains,
    required this.mayContain,
    this.containsSources = const {},
    this.mayContainSources = const {},
  });

  List<String> get allGroups => {...contains, ...mayContain}.toList();
}

/// AllergenDetector
/// ────────────────
/// Detects allergens on RAW ingredient text (before any stripping) and on
/// parsed [IngredientModel] `tags`, `name`, and `aliases` (NEVER `effects`).
///
/// Handles:
///   - Word-boundary matching with synonym groups
///   - Negations & plant/non-dairy homonyms (e.g. "gluten-free", "dairy free",
///     "almond milk", "oat milk", "coconut milk", "cocoa butter", "buckwheat")
///   - Explicit declarations ("contains ...") vs. advisories ("may contain ...",
///     "traces of ...", "made in a facility that handles ...")
class AllergenDetector {
  static const Map<String, List<String>> groupSynonyms = {
    'milk': [
      'milk',
      'skimmed milk powder',
      'skim milk powder',
      'full cream milk powder',
      'milk powder',
      'milk solids',
      'milk fat',
      'milk protein',
      'casein',
      'caseinate',
      'sodium caseinate',
      'calcium caseinate',
      'whey',
      'whey powder',
      'whey protein',
      'lactose',
      'lactalbumin',
      'butter',
      'buttermilk',
      'ghee',
      'clarified butter',
      'paneer',
      'curd',
      'dahi',
      'cream',
      'khoya',
      'mawa',
      'malai',
      'cheese',
      'yogurt',
      'yoghurt',
      'condensed milk',
      'evaporated milk',
      'dairy',
    ],
    'gluten/wheat': [
      'wheat',
      'wheat flour',
      'whole wheat',
      'refined flour',
      'maida',
      'atta',
      'semolina',
      'suji',
      'sooji',
      'rava',
      'barley',
      'malt',
      'malt extract',
      'barley malt',
      'rye',
      'spelt',
      'kamut',
      'triticale',
      'durum',
      'couscous',
      'bulgur',
      'seitan',
      'gluten',
    ],
    'peanut': [
      'peanut',
      'peanuts',
      'groundnut',
      'groundnuts',
      'arachis',
      'monkey nut',
      'peanut butter',
      'peanut oil',
      'peanut flour',
    ],
    'tree nuts': [
      'tree nut',
      'tree nuts',
      'almond',
      'almonds',
      'cashew',
      'cashews',
      'walnut',
      'walnuts',
      'pistachio',
      'pistachios',
      'hazelnut',
      'hazelnuts',
      'pecan',
      'pecans',
      'macadamia',
      'brazil nut',
      'brazil nuts',
      'pine nut',
      'pine nuts',
      'chestnut',
      'praline',
      'marzipan',
    ],
    'egg': [
      'egg',
      'eggs',
      'egg white',
      'egg yolk',
      'whole egg',
      'dried egg',
      'albumin',
      'albumen',
      'ovalbumin',
      'ovomucin',
      'lysozyme',
      'mayonnaise',
      'egg lecithin',
    ],
    'soy': [
      'soy',
      'soya',
      'soybean',
      'soybeans',
      'soyabean',
      'soy lecithin',
      'soya lecithin',
      'soy protein',
      'soy flour',
      'soy sauce',
      'tofu',
      'edamame',
      'miso',
      'tempeh',
    ],
    'fish': [
      'fish',
      'fish sauce',
      'fish oil',
      'anchovy',
      'anchovies',
      'cod',
      'salmon',
      'tuna',
      'mackerel',
      'sardine',
      'sardines',
      'haddock',
      'tilapia',
      'trout',
      'isinglass',
      'surimi',
    ],
    'shellfish': [
      'shellfish',
      'shrimp',
      'prawn',
      'prawns',
      'crab',
      'lobster',
      'crayfish',
      'crawfish',
      'crustacean',
      'crustaceans',
      'mussel',
      'mussels',
      'clam',
      'clams',
      'oyster',
      'oysters',
      'scallop',
      'scallops',
      'squid',
      'calamari',
    ],
    'sesame': [
      'sesame',
      'sesame seed',
      'sesame seeds',
      'sesame oil',
      'sesame paste',
      'tahini',
      'til',
      'gingelly',
    ],
    'mustard': [
      'mustard',
      'mustard seed',
      'mustard seeds',
      'mustard powder',
      'mustard oil',
      'mustard flour',
      'mustard sauce',
      'rai',
      'sarson',
    ],
  };

  /// Phrases that must NOT trigger the given allergen group when checking raw text.
  static const Map<String, List<String>> _groupExclusions = {
    'milk': [
      'dairy free',
      'dairy-free',
      'milk free',
      'milk-free',
      'lactose free',
      'lactose-free',
      'non-dairy',
      'nondairy',
      'almond milk',
      'oat milk',
      'coconut milk',
      'soy milk',
      'soya milk',
      'rice milk',
      'cashew milk',
      'hemp milk',
      'coconut cream',
      'cocoa butter',
      'shea butter',
      'peanut butter',
      'groundnut butter',
      'almond butter',
      'cashew butter',
      'sesame butter',
      'butter fruit',
      'milk thistle',
      'cream of tartar',
      'no milk',
      'no dairy',
      'without milk',
      'without dairy',
      'free from milk',
      'free from dairy',
    ],
    'gluten/wheat': [
      'gluten free',
      'gluten-free',
      'wheat free',
      'wheat-free',
      'no gluten',
      'no wheat',
      'without gluten',
      'without wheat',
      'free from gluten',
      'free from wheat',
      'buckwheat',
    ],
    'peanut': [
      'peanut free',
      'peanut-free',
      'peanuts free',
      'no peanut',
      'no peanuts',
      'without peanut',
      'without peanuts',
    ],
    'tree nuts': [
      'nut free',
      'nut-free',
      'tree nut free',
      'tree nut-free',
      'no nuts',
      'without nuts',
      'coconut',
      'nutmeg',
      'butternut',
    ],
    'egg': [
      'egg free',
      'egg-free',
      'eggs free',
      'eggless',
      'no egg',
      'no eggs',
      'without egg',
      'without eggs',
      'eggplant',
    ],
    'soy': [
      'soy free',
      'soy-free',
      'soya free',
      'soya-free',
      'no soy',
      'without soy',
    ],
    'fish': ['fish free', 'fish-free', 'no fish', 'without fish'],
    'shellfish': ['shellfish free', 'shellfish-free', 'no shellfish', 'without shellfish'],
    'sesame': ['sesame free', 'sesame-free', 'no sesame', 'without sesame'],
    'mustard': ['mustard free', 'mustard-free', 'no mustard', 'without mustard'],
  };

  static const Map<String, String> _onboardingAllergyMap = {
    'peanuts': 'peanut',
    'peanut': 'peanut',
    'tree nuts': 'tree nuts',
    'tree nut': 'tree nuts',
    'milk': 'milk',
    'dairy': 'milk',
    'lactose': 'milk',
    'eggs': 'egg',
    'egg': 'egg',
    'wheat': 'gluten/wheat',
    'gluten': 'gluten/wheat',
    'gluten/wheat': 'gluten/wheat',
    'soy': 'soy',
    'soya': 'soy',
    'fish': 'fish',
    'shellfish': 'shellfish',
    'sesame': 'sesame',
    'mustard': 'mustard',
  };

  static final RegExp _advisoryClauseRegex = RegExp(
    r'\b(?:may\s+contain(?:\s+traces\s+of)?|traces\s+of|(?:made|manufactured|processed|packed)\s+in\s+a\s+facility\s+(?:that\s+)?(?:handles|processes|uses)|(?:made|manufactured|processed)\s+on\s+(?:shared\s+)?equipment(?:\s+that\s+processes)?)\b[^.;)]*',
    caseSensitive: false,
  );

  static const Set<String> _noisyAliasEntries = {
    'gamma-butyrolactone',
    'lecithins',
    'azorubine',
  };

  /// Maps any saved allergy string (quick-add or custom) to a canonical group
  /// name (`milk`, `gluten/wheat`, `peanut`, `tree nuts`, `egg`, `soy`, `fish`,
  /// `shellfish`, `sesame`, `mustard`), or `null` if it is a custom allergen
  /// outside the built-in groups.
  static String? resolveGroup(String savedAllergy) {
    final norm = savedAllergy.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (norm.isEmpty) return null;

    if (_onboardingAllergyMap.containsKey(norm)) {
      return _onboardingAllergyMap[norm];
    }

    final candidates = <String>{norm, ..._singularPluralVariants(norm)};

    for (final entry in groupSynonyms.entries) {
      if (candidates.contains(entry.key)) return entry.key;
      for (final syn in entry.value) {
        if (candidates.contains(syn)) return entry.key;
      }
    }
    return null;
  }

  /// Backwards-compatible list of definite + advisory allergen groups.
  List<String> detect(List<IngredientModel> ingredients, String rawText) {
    final res = detectDetailed(ingredients, rawText);
    return res.contains.toList();
  }

  /// Runs structured allergen detection on RAW [rawText] first, then on parsed
  /// [ingredients] (`tags`, `name`, `aliases`; never `effects`).
  AllergenDetectionResult detectDetailed(
    List<IngredientModel> ingredients,
    String rawText,
  ) {
    final lowerRaw = rawText.toLowerCase();

    final advisoryMatches = _advisoryClauseRegex.allMatches(lowerRaw).toList();
    final advisoryText = advisoryMatches.map((m) => m.group(0) ?? '').join(' , ');
    final definiteText = lowerRaw.replaceAll(_advisoryClauseRegex, ' , ');

    final contains = <String>{};
    final mayContain = <String>{};
    final containsSources = <String, String>{};
    final mayContainSources = <String, String>{};

    // 1. Definite allergens from RAW text (excluding advisory clauses)
    for (final entry in groupSynonyms.entries) {
      final group = entry.key;
      final hit = _matchSynonymsInText(group, entry.value, definiteText);
      if (hit != null) {
        contains.add(group);
        containsSources[group] = hit;
      }
    }

    // 2. Definite allergens from parsed IngredientModel structured fields
    //    (`allergenGroup`, `tags`) or `name`/`aliases` when tags are absent.
    //    Never reads `effects`.
    for (final ing in ingredients) {
      if (ing.allergenGroup != null && ing.allergenGroup!.isNotEmpty) {
        final g = ing.allergenGroup!.toLowerCase().trim();
        if (groupSynonyms.containsKey(g)) {
          contains.add(g);
          containsSources.putIfAbsent(g, () => ing.name);
        }
      }
      bool hasStructuredTags = ing.tags.isNotEmpty || ing.allergenGroup != null;
      for (final tag in ing.tags) {
        if (tag.startsWith('allergen:')) {
          final group = tag.substring('allergen:'.length);
          contains.add(group);
          containsSources.putIfAbsent(group, () => ing.name);
        }
      }

      if (hasStructuredTags) continue;

      final idLower = ing.id.toLowerCase();
      final ingTokens = <String>[
        ing.name.toLowerCase(),
        if (!_noisyAliasEntries.contains(idLower))
          ...ing.aliases.map((a) => a.toLowerCase()),
      ].join(' , ');

      for (final entry in groupSynonyms.entries) {
        final group = entry.key;
        if (contains.contains(group)) continue;
        final hit = _matchSynonymsInText(group, entry.value, ingTokens);
        if (hit != null) {
          contains.add(group);
          containsSources[group] = ing.name;
        }
      }
    }

    // 3. Advisory cross-contamination allergens ("may contain ...", "traces of ...", etc.)
    if (advisoryText.trim().isNotEmpty) {
      for (final entry in groupSynonyms.entries) {
        final group = entry.key;
        if (contains.contains(group)) continue;
        final hit = _matchSynonymsInText(group, entry.value, advisoryText);
        if (hit != null) {
          mayContain.add(group);
          mayContainSources[group] = hit;
        }
      }
    }

    return AllergenDetectionResult(
      contains: contains,
      mayContain: mayContain,
      containsSources: containsSources,
      mayContainSources: mayContainSources,
    );
  }

  /// Fallback matcher for unknown custom allergy strings outside the built-in
  /// allergen groups (e.g., "kiwi", "garlic"). Checks word boundaries on raw
  /// text and parsed ingredient names/aliases, respecting "<x>-free" negations.
  ({bool inContains, bool inMayContain, String source}) detectCustomAllergy(
    String customAllergy,
    List<IngredientModel> ingredients,
    String rawText,
  ) {
    final norm = customAllergy.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (norm.isEmpty) {
      return (inContains: false, inMayContain: false, source: '');
    }

    final variants = _singularPluralVariants(norm);
    final lowerRaw = rawText.toLowerCase();
    final advisoryText = _advisoryClauseRegex
        .allMatches(lowerRaw)
        .map((m) => m.group(0) ?? '')
        .join(' , ');
    final definiteText = lowerRaw.replaceAll(_advisoryClauseRegex, ' , ');

    final negations = <String>[
      for (final v in variants) ...[
        '$v free',
        '$v-free',
        'no $v',
        'without $v',
        'free from $v',
      ],
    ];

    final maskedDefinite = _maskPhrases(definiteText, negations);
    for (final v in variants) {
      if (_wordBoundaryContains(maskedDefinite, v)) {
        return (inContains: true, inMayContain: false, source: norm);
      }
    }

    for (final ing in ingredients) {
      final fields = [ing.name, ...ing.aliases].map((s) => s.toLowerCase()).join(' , ');
      final maskedFields = _maskPhrases(fields, negations);
      for (final v in variants) {
        if (_wordBoundaryContains(maskedFields, v)) {
          return (inContains: true, inMayContain: false, source: ing.name);
        }
      }
    }

    final maskedAdvisory = _maskPhrases(advisoryText, negations);
    for (final v in variants) {
      if (_wordBoundaryContains(maskedAdvisory, v)) {
        return (inContains: false, inMayContain: true, source: norm);
      }
    }

    return (inContains: false, inMayContain: false, source: '');
  }

  String? _matchSynonymsInText(
    String group,
    List<String> synonyms,
    String text,
  ) {
    if (text.trim().isEmpty) return null;
    final exclusions = _groupExclusions[group] ?? const [];
    final masked = _maskPhrases(text, exclusions);

    for (final syn in synonyms) {
      if (_wordBoundaryContains(masked, syn)) {
        return syn;
      }
    }
    return null;
  }

  static String _maskPhrases(String text, List<String> phrases) {
    var result = text;
    for (final phrase in phrases) {
      final pat = RegExp('\\b${RegExp.escape(phrase)}\\b', caseSensitive: false);
      result = result.replaceAll(pat, ' ');
    }
    return result;
  }

  static bool _wordBoundaryContains(String text, String term) {
    final pat = RegExp('\\b${RegExp.escape(term)}\\b', caseSensitive: false);
    return pat.hasMatch(text);
  }

  static Set<String> _singularPluralVariants(String word) {
    final variants = <String>{word};
    if (word.endsWith('ies') && word.length > 4) {
      variants.add('${word.substring(0, word.length - 3)}y');
    } else if (word.endsWith('es') && word.length > 3) {
      variants.add(word.substring(0, word.length - 2));
    } else if (word.endsWith('s') && word.length > 2) {
      variants.add(word.substring(0, word.length - 1));
    } else {
      variants.add('${word}s');
    }
    return variants;
  }
}

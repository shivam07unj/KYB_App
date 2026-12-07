// Offline ingredient DB builder for Know Your Bite (KYB).
//
// Downloads Open Food Facts taxonomies (additives, ingredients, allergens)
// from https://world.openfoodfacts.org/data/taxonomies/ (ODbL), extracts
// canonical names, English + Hindi/regional synonyms, E-number/INS codes,
// vegan/vegetarian flags, and allergen groups, marks plain foods as
// "neutral food ingredient", and merges them with
// assets/data/merged_ingredients_final.json where curated entries win on
// type, risk rating, and effects.
//
// Usage:
//   dart run tool/build_ingredient_db.dart [--refresh]

import 'dart:convert';
import 'dart:io';

const String _offTaxonomyBase =
    'https://world.openfoodfacts.org/data/taxonomies';
const List<String> _indianLangCodes = [
  'hi', // Hindi
  'bn', // Bengali
  'ta', // Tamil
  'te', // Telugu
  'mr', // Marathi
  'gu', // Gujarati
  'kn', // Kannada
  'ml', // Malayalam
  'pa', // Punjabi
  'ur', // Urdu
  'as', // Assamese
  'or', // Odia
  'ne', // Nepali
  'sa', // Sanskrit
];

const Set<String> _nonDairyExclusions = {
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
  'almond butter',
  'cashew butter',
  'peanut butter',
  'sunflower lecithin',
  'nutmeg',
  'butternut squash',
  'water chestnut',
  'coconut',
};

const Map<String, List<String>> _indianStapleSynonyms = {
  'rice': ['chawal', 'bhaat', 'basmati rice', 'sona masoori'],
  'wheat flour': ['maida', 'atta', 'gehun ka atta', 'refined wheat flour'],
  'whole wheat flour': ['atta', 'whole wheat atta', 'chakki atta', 'gehun ka atta'],
  'semolina': ['suji', 'sooji', 'rava', 'bombay rava'],
  'chickpea flour': ['besan', 'gram flour', 'chana flour'],
  'gram flour': ['besan', 'chickpea flour'],
  'milk': ['doodh', 'cow milk', 'buffalo milk', 'toned milk'],
  'yogurt': ['curd', 'dahi', 'curd / dahi'],
  'curd': ['dahi', 'yogurt', 'yoghurt'],
  'cottage cheese': ['paneer'],
  'paneer': ['cottage cheese', 'indian cottage cheese'],
  'ghee': ['clarified butter', 'shudh ghee', 'cow ghee'],
  'butter': ['makhan', 'white butter', 'table butter'],
  'sugar': ['cheeni', 'shakkar', 'cane sugar', 'white sugar', 'sucrose'],
  'jaggery': ['gur', 'gud', 'cane jaggery'],
  'salt': ['namak', 'table salt', 'common salt', 'sodium chloride'],
  'black salt': ['kala namak'],
  'rock salt': ['sendha namak'],
  'turmeric': ['haldi', 'turmeric powder'],
  'turmeric root': ['haldi', 'kacchi haldi'],
  'cumin': ['jeera', 'zeera', 'cumin seeds'],
  'coriander': ['dhania', 'dhaniya', 'coriander seeds'],
  'cardamom': ['elaichi', 'ilaychi'],
  'cloves': ['laung', 'lavang'],
  'cinnamon': ['dalchini'],
  'black pepper': ['kali mirch'],
  'asafoetida': ['hing'],
  'tamarind': ['imli'],
  'amchur': ['dry mango powder', 'aamchoor'],
  'fenugreek': ['methi'],
  'fennel seeds': ['saunf'],
  'mustard': ['rai', 'sarson', 'mustard seeds'],
  'sesame seeds': ['til', 'sesame', 'gingelly'],
  'peanuts': ['moongfali', 'mungfali', 'groundnut', 'groundnuts'],
  'almonds': ['badam'],
  'cashews': ['kaju', 'cashew nuts'],
  'walnuts': ['akhrot'],
  'pistachios': ['pista'],
  'raisins': ['kishmish'],
  'lentils': ['dal', 'daal'],
  'palm oil': ['palmolein', 'palm olein', 'refined palm oil', 'palm oil (palmolein)'],
  'coconut oil': ['nariyal tel'],
  'water': ['paani', 'jal', 'aqua', 'drinking water'],
  'onion': ['pyaaz', 'pyaz', 'kanda'],
  'garlic': ['lahsun', 'lehsun'],
  'ginger': ['adrak'],
  'potato': ['aloo'],
  'tomato': ['tamatar'],
  'oats': ['jai', 'rolled oats', 'oatmeal'],
};

Future<void> main(List<String> args) async {
  final refresh = args.contains('--refresh');
  final cacheDir = Directory('tool/.cache');
  if (!cacheDir.existsSync()) {
    cacheDir.createSync(recursive: true);
  }

  final additivesFile = File('${cacheDir.path}/additives.json');
  final allergensFile = File('${cacheDir.path}/allergens.json');
  final ingredientsFile = File('${cacheDir.path}/ingredients.json');

  await _ensureDownloaded('$_offTaxonomyBase/additives.json', additivesFile,
      refresh: refresh);
  await _ensureDownloaded('$_offTaxonomyBase/allergens.json', allergensFile,
      refresh: refresh);
  await _ensureDownloaded('$_offTaxonomyBase/ingredients.json', ingredientsFile,
      refresh: refresh);

  final curatedFile = File('assets/data/merged_ingredients_final.json');
  if (!curatedFile.existsSync()) {
    stderr.writeln('ERROR: ${curatedFile.path} not found.');
    exitCode = 1;
    return;
  }

  stdout.writeln('Parsing JSON sources...');
  final additivesRaw =
      jsonDecode(additivesFile.readAsStringSync()) as Map<String, dynamic>;
  final allergensRaw =
      jsonDecode(allergensFile.readAsStringSync()) as Map<String, dynamic>;
  final ingredientsRaw =
      jsonDecode(ingredientsFile.readAsStringSync()) as Map<String, dynamic>;
  final curatedRaw =
      jsonDecode(curatedFile.readAsStringSync()) as Map<String, dynamic>;

  final Map<String, Map<String, dynamic>> offEntries = {};
  final Map<String, String> eNumberToOffKey = {};

  // ── 1. Process OFF additives.json ────────────────────────────────────
  int offAdditivesImported = 0;
  for (final e in additivesRaw.entries) {
    final entry = _convertOffAdditive(e.key, e.value as Map<String, dynamic>);
    if (entry == null) continue;
    final id = entry['id'] as String;
    offEntries[id] = entry;
    offAdditivesImported++;

    final eNum = (entry['e_number'] as String?)?.toLowerCase();
    if (eNum != null && eNum.isNotEmpty) {
      eNumberToOffKey[eNum] = id;
    }
  }

  // ── 2. Build allergen parent lookup & process OFF ingredients.json ────
  final Map<String, String> directAllergenByTag = {};
  for (final e in allergensRaw.entries) {
    final mapped = _mapOffAllergenTag(e.key);
    if (mapped != null) {
      directAllergenByTag[e.key] = mapped;
    }
  }

  final Map<String, String?> memoAllergen = {};
  String? resolveAllergenFromParents(String tag, Set<String> visiting) {
    if (memoAllergen.containsKey(tag)) return memoAllergen[tag];
    if (!visiting.add(tag)) return null;

    final direct = directAllergenByTag[tag];
    if (direct != null) {
      memoAllergen[tag] = direct;
      return direct;
    }

    final node = ingredientsRaw[tag];
    if (node is Map<String, dynamic>) {
      final explicit = _extractExplicitAllergen(node);
      if (explicit != null) {
        memoAllergen[tag] = explicit;
        return explicit;
      }

      // Skip dairy/nut propagation for known plant milks / non-dairy homonyms
      final enName = ((node['name'] as Map?)?['en']?.toString() ?? '')
          .toLowerCase()
          .trim();
      if (_nonDairyExclusions.contains(enName)) {
        memoAllergen[tag] = null;
        return null;
      }

      final parents = List<String>.from(node['parents'] as List? ?? []);
      for (final p in parents) {
        final found = resolveAllergenFromParents(p, visiting);
        if (found != null) {
          memoAllergen[tag] = found;
          return found;
        }
      }
    }
    memoAllergen[tag] = null;
    return null;
  }

  int offIngredientsImported = 0;
  for (final e in ingredientsRaw.entries) {
    final tag = e.key;
    final node = e.value as Map<String, dynamic>;

    // Must have an English name, en: prefix, or Indian regional name
    final namesMap = node['name'] as Map<String, dynamic>? ?? {};
    final hasEnName = namesMap['en'] != null &&
        namesMap['en'].toString().trim().isNotEmpty;
    final hasIndianName = _indianLangCodes.any((c) =>
        namesMap[c] != null && namesMap[c].toString().trim().isNotEmpty);
    if (!hasEnName && !hasIndianName && !tag.startsWith('en:')) {
      continue;
    }

    // If this is an E-number entry already covered by additives.json, enrich it
    final eCodeFromNode = _extractAdditiveCode(tag, node);
    if (eCodeFromNode != null &&
        eNumberToOffKey.containsKey(eCodeFromNode.toLowerCase())) {
      final targetKey = eNumberToOffKey[eCodeFromNode.toLowerCase()]!;
      _enrichEntryFromOffNode(offEntries[targetKey]!, node,
          allergenGroup: resolveAllergenFromParents(tag, {}));
      continue;
    }

    final converted = _convertOffIngredient(
      tag,
      node,
      allergenGroup: resolveAllergenFromParents(tag, {}),
    );
    if (converted == null) continue;
    final id = converted['id'] as String;
    if (offEntries.containsKey(id)) {
      _mergeAliasAndFlags(offEntries[id]!, converted);
    } else {
      offEntries[id] = converted;
      offIngredientsImported++;
    }
  }

  // ── 3. Process OFF allergens.json ────────────────────────────────────
  int offAllergensImported = 0;
  for (final e in allergensRaw.entries) {
    if (e.key == 'en:none') continue;
    final node = e.value as Map<String, dynamic>;
    final namesMap = node['name'] as Map<String, dynamic>? ?? {};
    final rawEn = namesMap['en']?.toString().trim() ??
        _humanizeTag(e.key);
    final id = rawEn.toLowerCase();
    if (id.isEmpty) continue;
    final group = _mapOffAllergenTag(e.key);

    if (offEntries.containsKey(id)) {
      offEntries[id]!['allergen_group'] ??= group;
      _addRegionalAliases(offEntries[id]!, namesMap);
    } else {
      final aliases = _collectSynonyms(namesMap, excludeCanonical: id);
      offEntries[id] = {
        'id': id,
        'name': _titleCase(rawEn),
        'aliases': aliases,
        if (group != null) 'allergen_group': group,
        'type': 'neutral food ingredient',
        'category': 'food',
        'description': {
          'short': group != null
              ? 'Food ingredient (allergen group: $group) from Open Food Facts.'
              : 'Food ingredient from Open Food Facts.',
          'detailed': '',
          'extra': <String>[],
        },
        'effects': <String>[],
        'source': ['Open Food Facts'],
        'confidence': 'medium',
        'tags': <String>['whole_food'],
      };
      offAllergensImported++;
    }
  }

  // ── 4. Merge with curated merged_ingredients_final.json ──────────────
  // Curated entries WIN on type (except whole food -> neutral food ingredient),
  // risk rating, and effects.
  final Map<String, Map<String, dynamic>> merged = {};

  // Copy OFF entries first
  for (final e in offEntries.entries) {
    merged[e.key] = e.value;
  }

  // Build quick lookup from e_number -> key inside offEntries ONLY
  // so matching never removes or overwrites another curated entry.
  final Map<String, String> offByENum = {};
  for (final e in offEntries.entries) {
    final eNum = (e.value['e_number'] as String?)?.toLowerCase();
    if (eNum != null && eNum.isNotEmpty) {
      offByENum[eNum] = e.key;
    }
  }
  final Set<String> curatedKeys =
      curatedRaw.keys.map((k) => k.toLowerCase().trim()).toSet();

  int curatedMatchedOff = 0;
  for (final entry in curatedRaw.entries) {
    final curatedKey = entry.key.toLowerCase().trim();
    final curated = Map<String, dynamic>.from(entry.value as Map);
    final curatedAliases = List<String>.from(curated['aliases'] as List? ?? []);
    final curatedType = (curated['type'] as String? ?? '').trim();

    // Locate any matching OFF entry (by exact key or by E/INS code),
    // never touching already-merged curated entries.
    String? matchedOffKey =
        offEntries.containsKey(curatedKey) ? curatedKey : null;
    if (matchedOffKey == null) {
      final curatedCode = _findECodeInAliases(curatedAliases);
      if (curatedCode != null) {
        final candidate = offByENum[curatedCode.toLowerCase()];
        if (candidate != null &&
            offEntries.containsKey(candidate) &&
            !curatedKeys.contains(candidate)) {
          matchedOffKey = candidate;
        }
      }
    }

    Map<String, dynamic>? offMatch;
    if (matchedOffKey != null) {
      offMatch = offEntries.remove(matchedOffKey);
      merged.remove(matchedOffKey);
      curatedMatchedOff++;
    }

    // If an earlier curated key already populated this normalized key (e.g. tbhq + TBHQ),
    // combine their aliases, effects, and detailed description without losing data.
    final prevCurated = curatedKeys.contains(curatedKey) && merged.containsKey(curatedKey)
        ? merged[curatedKey]
        : null;

    // Build final merged curated entry:
    // - Preserve curated risk & effects & description & tags verbatim.
    // - Mark curated 'whole food' entries (and plain staple overrides like
    //   refined flour/maida, ghee) as 'neutral food ingredient' (Req 2).
    const plainFoodOverrides = {
      'refined flour',
      'ghee',
      'curd',
      'paneer',
      'dahi',
      'besan',
      'semolina',
    };
    final isWholeFood = curatedType.toLowerCase() == 'whole food' ||
        plainFoodOverrides.contains(curatedKey);
    final resolvedType =
        isWholeFood ? 'neutral food ingredient' : curatedType;
    final tags = <String>{
      ...List<String>.from(prevCurated?['tags'] as List? ?? []),
      ...List<String>.from(curated['tags'] as List? ?? []),
      if (isWholeFood) 'whole_food',
    }.toList();

    final mergedAliases = <String>{
      ...List<String>.from(prevCurated?['aliases'] as List? ?? []),
      ...curatedAliases,
      if (offMatch != null) ...List<String>.from(offMatch['aliases'] as List? ?? []),
      ...(_indianStapleSynonyms[curatedKey] ?? const []),
    }.where((a) => a.trim().isNotEmpty && a.toLowerCase().trim() != curatedKey).toList();

    final eNum = offMatch?['e_number'] ??
        prevCurated?['e_number'] ??
        _findECodeInAliases(mergedAliases);
    final insNum = offMatch?['ins_number'] ??
        prevCurated?['ins_number'] ??
        _findInsCodeInAliases(mergedAliases) ??
        eNum;
    final sources = <String>{
      ...List<String>.from(prevCurated?['source'] as List? ?? []),
      ...List<String>.from(curated['source'] as List? ?? []),
      if (offMatch != null) 'Open Food Facts',
    }.toList();

    final allergenGroup = offMatch?['allergen_group'] ??
        prevCurated?['allergen_group'] ??
        _inferAllergenGroupFromName(curatedKey);

    final curatedDesc = Map<String, dynamic>.from(
        curated['description'] as Map? ?? const {'short': '', 'detailed': '', 'extra': []});
    if ((curatedDesc['detailed'] as String? ?? '').isEmpty &&
        (prevCurated?['description']?['detailed'] as String? ?? '').isNotEmpty) {
      curatedDesc['detailed'] = prevCurated!['description']['detailed'];
    }

    final mergedEffects = <String>{
      ...List<String>.from(prevCurated?['effects'] as List? ?? []),
      ...List<String>.from(curated['effects'] as List? ?? []),
    }.toList();

    merged[curatedKey] = {
      'id': curatedKey,
      'name': prevCurated?['name'] ?? curated['name'] ?? _titleCase(curatedKey),
      'aliases': mergedAliases,
      if (eNum != null) 'e_number': eNum,
      if (insNum != null) 'ins_number': insNum,
      if ((offMatch?['vegan'] ?? prevCurated?['vegan']) != null)
        'vegan': offMatch?['vegan'] ?? prevCurated?['vegan'],
      if ((offMatch?['vegetarian'] ?? prevCurated?['vegetarian']) != null)
        'vegetarian': offMatch?['vegetarian'] ?? prevCurated?['vegetarian'],
      if (allergenGroup != null) 'allergen_group': allergenGroup,
      'type': prevCurated?['type'] ?? resolvedType,
      'category': prevCurated?['category'] ?? curated['category'] ?? 'chemical',
      if ((prevCurated?['risk'] ?? curated['risk']) != null)
        'risk': prevCurated?['risk'] ?? curated['risk'],
      'description': curatedDesc,
      'effects': mergedEffects,
      'source': sources,
      'confidence': prevCurated?['confidence'] ?? curated['confidence'] ?? 'high',
      'tags': tags,
    };
  }

  // Ensure staple plain food aliases are enriched on OFF-only entries too
  for (final e in _indianStapleSynonyms.entries) {
    final existing = merged[e.key];
    if (existing != null) {
      final aliases = <String>{
        ...List<String>.from(existing['aliases'] as List? ?? []),
        ...e.value,
      }.toList();
      existing['aliases'] = aliases;
      if ((existing['type'] as String? ?? '').isEmpty) {
        existing['type'] = 'neutral food ingredient';
      }
    }
  }

  // Ensure key Indian staples exist if missing from both
  const requiredPlainStaples = <String, Map<String, dynamic>>{
    'whole wheat flour': {
      'aliases': ['atta', 'whole wheat atta', 'chakki atta', 'gehun ka atta', 'wholemeal flour'],
      'allergen_group': 'gluten/wheat',
      'vegan': 'yes',
      'vegetarian': 'yes',
    },
    'curd': {
      'aliases': ['dahi', 'yogurt', 'yoghurt', 'plain curd'],
      'allergen_group': 'milk',
      'vegan': 'no',
      'vegetarian': 'yes',
    },
  };
  for (final req in requiredPlainStaples.entries) {
    if (!merged.containsKey(req.key)) {
      merged[req.key] = {
        'id': req.key,
        'name': _titleCase(req.key),
        'aliases': req.value['aliases'],
        'vegan': req.value['vegan'],
        'vegetarian': req.value['vegetarian'],
        'allergen_group': req.value['allergen_group'],
        'type': 'neutral food ingredient',
        'category': 'food',
        'risk': 'safe',
        'description': {
          'short': 'Common neutral food ingredient.',
          'detailed': '',
          'extra': <String>[],
        },
        'effects': <String>[],
        'source': ['Open Food Facts'],
        'confidence': 'high',
        'tags': <String>['whole_food'],
      };
    }
  }

  // Sort deterministically by key
  final sortedKeys = merged.keys.toList()..sort();
  final Map<String, dynamic> sortedOutput = {
    for (final k in sortedKeys) k: merged[k],
  };

  final outFile = File('assets/data/ingredients_extended.json');
  outFile.writeAsStringSync(jsonEncode(sortedOutput));

  // ── 5. Report summary statistics ─────────────────────────────────────
  int withRiskRating = 0;
  final riskCounts = <String, int>{};
  int neutralFoodCount = 0;
  int withENum = 0;
  int withVeganFlag = 0;
  int withAllergenGroup = 0;
  int withIndianSynonyms = 0;
  final nonAsciiIndian = RegExp(r'[\u0900-\u0DFF]');

  for (final v in sortedOutput.values) {
    final m = v as Map<String, dynamic>;
    final r = m['risk'] as String?;
    if (r != null && r.isNotEmpty) {
      withRiskRating++;
      riskCounts[r] = (riskCounts[r] ?? 0) + 1;
    }
    if (m['type'] == 'neutral food ingredient') neutralFoodCount++;
    if (m['e_number'] != null) withENum++;
    if (m['vegan'] != null || m['vegetarian'] != null) withVeganFlag++;
    if (m['allergen_group'] != null) withAllergenGroup++;
    final aliases = List<String>.from(m['aliases'] as List? ?? []);
    if (aliases.any((a) => nonAsciiIndian.hasMatch(a))) {
      withIndianSynonyms++;
    }
  }

  stdout.writeln('\n=== INGREDIENT DB BUILD REPORT ===');
  stdout.writeln('Curated entries (merged_ingredients_final.json): ${curatedRaw.length}');
  stdout.writeln('OFF additives imported/matched: $offAdditivesImported');
  stdout.writeln('OFF ingredients imported: $offIngredientsImported');
  stdout.writeln('OFF allergens imported: $offAllergensImported');
  stdout.writeln('Curated entries enriched with OFF match: $curatedMatchedOff');
  stdout.writeln('Merged total entries (ingredients_extended.json): ${sortedOutput.length}');
  stdout.writeln('Entries with a risk rating: $withRiskRating $riskCounts');
  stdout.writeln('Neutral food ingredient entries: $neutralFoodCount');
  stdout.writeln('Entries with E-number/INS: $withENum');
  stdout.writeln('Entries with vegan/vegetarian flag: $withVeganFlag');
  stdout.writeln('Entries with allergen group: $withAllergenGroup');
  stdout.writeln('Entries with Indian regional script synonyms: $withIndianSynonyms');
  stdout.writeln(
    'Output size: ${(outFile.lengthSync() / (1024 * 1024)).toStringAsFixed(2)} MB -> ${outFile.path}',
  );
}

Future<void> _ensureDownloaded(
  String url,
  File dest, {
  required bool refresh,
}) async {
  if (dest.existsSync() && !refresh && dest.lengthSync() > 0) {
    stdout.writeln('Using cached ${dest.path} (${dest.lengthSync()} bytes)');
    return;
  }
  stdout.writeln('Downloading $url ...');
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 12);
  try {
    final req = await client.getUrl(Uri.parse(url));
    req.headers.set('User-Agent', 'KnowYourBite/1.0 (build script)');
    final res = await req.close().timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw HttpException('HTTP ${res.statusCode} for $url');
    }
    final bytes = await res.fold<List<int>>([], (acc, chunk) => acc..addAll(chunk));
    dest.writeAsBytesSync(bytes);
    stdout.writeln('Saved ${dest.path} (${bytes.length} bytes)');
  } finally {
    client.close();
  }
}

Map<String, dynamic>? _convertOffAdditive(
    String tag, Map<String, dynamic> node) {
  final namesMap = node['name'] as Map<String, dynamic>? ?? {};
  final rawEn = namesMap['en']?.toString().trim() ?? _humanizeTag(tag);
  final eCode = _extractAdditiveCode(tag, node);
  final strippedEn = _stripAdditiveCodePrefix(rawEn);
  final canonical = (strippedEn.isNotEmpty ? strippedEn : rawEn).trim();
  final id = canonical.toLowerCase();
  if (id.isEmpty) return null;

  final aliases = <String>{
    ..._collectSynonyms(namesMap, excludeCanonical: id, stripCodePrefix: true),
  };
  if (eCode != null && eCode.isNotEmpty) {
    aliases.add('E${eCode.toUpperCase()}');
    aliases.add('INS ${eCode.toUpperCase()}');
  }
  if (rawEn.toLowerCase() != id) {
    aliases.add(rawEn);
  }

  final type = _mapAdditiveClass(node);
  final vegan = _readFlag(node['vegan']);
  final vegetarian = _readFlag(node['vegetarian']);

  // Conservative evidence-based risk only when EFSA marks overexposure high
  String? risk;
  final efsaOverexposure =
      (node['efsa_evaluation_overexposure_risk'] as Map?)?['en']?.toString();
  if (efsaOverexposure == 'en:high') {
    risk = 'caution';
  }

  final efsaTitle = (node['efsa_evaluation'] as Map?)?['en']?.toString() ?? '';

  return {
    'id': id,
    'name': _titleCase(canonical),
    'aliases': aliases.toList(),
    if (eCode != null && eCode.isNotEmpty) 'e_number': eCode.toUpperCase(),
    if (eCode != null && eCode.isNotEmpty) 'ins_number': eCode.toUpperCase(),
    if (vegan != null) 'vegan': vegan,
    if (vegetarian != null) 'vegetarian': vegetarian,
    'type': type,
    'category': 'chemical',
    if (risk != null) 'risk': risk,
    'description': {
      'short': eCode != null
          ? 'Food additive E${eCode.toUpperCase()} ($type) from Open Food Facts.'
          : 'Food additive ($type) from Open Food Facts.',
      'detailed': efsaTitle,
      'extra': <String>[],
    },
    'effects': <String>[],
    'source': ['Open Food Facts'],
    'confidence': 'medium',
    'tags': <String>[],
  };
}

Map<String, dynamic>? _convertOffIngredient(
  String tag,
  Map<String, dynamic> node, {
  String? allergenGroup,
}) {
  final namesMap = node['name'] as Map<String, dynamic>? ?? {};
  final rawEn = namesMap['en']?.toString().trim();
  final fallbackKey = _humanizeTag(tag);
  final canonicalRaw =
      (rawEn != null && rawEn.isNotEmpty) ? rawEn : fallbackKey;
  final id = canonicalRaw.toLowerCase().trim();
  if (id.isEmpty || id.length < 2) return null;

  const genericClassIds = {
    'additive',
    'food additive',
    'colour',
    'color',
    'colouring',
    'coloring',
    'food colouring',
    'food coloring',
    'flavouring',
    'flavoring',
    'flavour',
    'flavor',
    'emulsifier',
    'preservative',
    'sweetener',
    'stabiliser',
    'stabilizer',
    'thickener',
    'antioxidant',
    'acidity regulator',
    'raising agent',
    'humectant',
    'glazing agent',
    'gelling agent',
    'anti caking agent',
    'anti-caking agent',
    'sequestrant',
  };
  if (genericClassIds.contains(id)) return null;

  final isAdditive = node.containsKey('additives_classes') ||
      node.containsKey('e_number') ||
      ((node['parents'] as List?)?.any(
              (p) => p == 'en:food-additive' || p == 'en:additive') ??
          false);

  final type =
      isAdditive ? _mapAdditiveClass(node) : 'neutral food ingredient';

  final aliases = <String>{
    ..._collectSynonyms(namesMap, excludeCanonical: id),
    if (fallbackKey.toLowerCase() != id && tag.startsWith('en:')) fallbackKey,
    ..._extractIfctSynonyms(node, excludeCanonical: id),
    ...(_indianStapleSynonyms[id] ?? const []),
  };

  final vegan = _readFlag(node['vegan']);
  final vegetarian = _readFlag(node['vegetarian']);
  final descEn = (node['description'] as Map?)?['en']?.toString() ?? '';
  final eCode = _extractAdditiveCode(tag, node);

  final tags = <String>[
    if (!isAdditive) 'whole_food',
  ];

  return {
    'id': id,
    'name': _titleCase(canonicalRaw),
    'aliases': aliases.toList(),
    if (eCode != null && eCode.isNotEmpty) 'e_number': eCode.toUpperCase(),
    if (eCode != null && eCode.isNotEmpty) 'ins_number': eCode.toUpperCase(),
    if (vegan != null) 'vegan': vegan,
    if (vegetarian != null) 'vegetarian': vegetarian,
    if (allergenGroup != null) 'allergen_group': allergenGroup,
    'type': type,
    'category': isAdditive ? 'chemical' : 'food',
    // Plain uncurated OFF ingredients stay unrated (risk omitted) until curated
    'description': {
      'short': descEn.isNotEmpty
          ? (descEn.length > 220 ? '${descEn.substring(0, 217)}...' : descEn)
          : (isAdditive
              ? 'Food additive ($type) from Open Food Facts.'
              : 'Plain food ingredient from Open Food Facts.'),
      'detailed': descEn,
      'extra': <String>[],
    },
    'effects': <String>[],
    'source': ['Open Food Facts'],
    'confidence': 'medium',
    'tags': tags,
  };
}

void _enrichEntryFromOffNode(
  Map<String, dynamic> target,
  Map<String, dynamic> node, {
  String? allergenGroup,
}) {
  final namesMap = node['name'] as Map<String, dynamic>? ?? {};
  final aliases = <String>{
    ...List<String>.from(target['aliases'] as List? ?? []),
    ..._collectSynonyms(namesMap,
        excludeCanonical: target['id'] as String, stripCodePrefix: true),
  };
  target['aliases'] = aliases.toList();
  target['vegan'] ??= _readFlag(node['vegan']);
  target['vegetarian'] ??= _readFlag(node['vegetarian']);
  target['allergen_group'] ??= allergenGroup;
}

void _mergeAliasAndFlags(
    Map<String, dynamic> target, Map<String, dynamic> incoming) {
  final aliases = <String>{
    ...List<String>.from(target['aliases'] as List? ?? []),
    ...List<String>.from(incoming['aliases'] as List? ?? []),
  };
  target['aliases'] = aliases.toList();
  target['vegan'] ??= incoming['vegan'];
  target['vegetarian'] ??= incoming['vegetarian'];
  target['allergen_group'] ??= incoming['allergen_group'];
  target['e_number'] ??= incoming['e_number'];
  target['ins_number'] ??= incoming['ins_number'];
}

void _addRegionalAliases(
    Map<String, dynamic> target, Map<String, dynamic> namesMap) {
  final aliases = <String>{
    ...List<String>.from(target['aliases'] as List? ?? []),
    ..._collectSynonyms(namesMap, excludeCanonical: target['id'] as String),
  };
  target['aliases'] = aliases.toList();
}

List<String> _collectSynonyms(
  Map<String, dynamic> namesMap, {
  required String excludeCanonical,
  bool stripCodePrefix = false,
}) {
  final result = <String>{};
  for (final code in ['en', ..._indianLangCodes]) {
    final val = namesMap[code]?.toString().trim();
    if (val == null || val.isEmpty) continue;
    final cleaned = stripCodePrefix ? _stripAdditiveCodePrefix(val) : val;
    if (cleaned.isNotEmpty && cleaned.toLowerCase() != excludeCanonical) {
      result.add(cleaned);
    }
  }
  return result.toList();
}

List<String> _extractIfctSynonyms(
  Map<String, dynamic> node, {
  required String excludeCanonical,
}) {
  final out = <String>{};
  for (final key in ['ifct_food_name', 'ifct_food_2_name', 'ifct_proxy_food_name']) {
    final val = (node[key] as Map?)?['en']?.toString().trim();
    if (val != null && val.isNotEmpty && val.toLowerCase() != excludeCanonical) {
      out.add(val);
    }
  }
  return out.toList();
}

String? _extractAdditiveCode(String tag, Map<String, dynamic> node) {
  final eNumField = (node['e_number'] as Map?)?['en']?.toString().trim();
  // Prefer tag suffix (e.g. en:e343i -> 343i over e_number 343) when tag is e-code
  final tagMatch = RegExp(r'^[a-z]{2}:e(\d{3,4}[a-z]*)$', caseSensitive: false)
      .firstMatch(tag);
  if (tagMatch != null) return tagMatch.group(1);
  if (eNumField != null &&
      RegExp(r'^\d{3,4}[a-z]*$', caseSensitive: false).hasMatch(eNumField)) {
    return eNumField;
  }
  return null;
}

String _stripAdditiveCodePrefix(String raw) {
  return raw
      .replaceFirst(RegExp(r'^E\s*\d{3,4}[a-z]*\s*-\s*', caseSensitive: false), '')
      .trim();
}

String _mapAdditiveClass(Map<String, dynamic> node) {
  if ((node['sweetener'] as Map?)?['en'] == 'yes' ||
      (node['non_nutritive_sweetener'] as Map?)?['en'] == 'yes') {
    return 'sweetener';
  }
  final raw = (node['additives_classes'] as Map?)?['en']?.toString() ?? '';
  final lower = raw.toLowerCase();
  const mappings = <String, String>{
    'sweetener': 'sweetener',
    'flavour-enhancer': 'flavor enhancer',
    'flavor-enhancer': 'flavor enhancer',
    'colour': 'colorant',
    'color': 'colorant',
    'preservative': 'preservative',
    'emulsifier': 'emulsifier',
    'stabiliser': 'stabilizer',
    'stabilizer': 'stabilizer',
    'thickener': 'thickener',
    'acidity-regulator': 'acidity regulator',
    'antioxidant': 'antioxidant',
    'anti-caking-agent': 'anti-caking agent',
    'raising-agent': 'raising agent',
    'gelling-agent': 'gelling agent',
    'humectant': 'humectant',
    'glazing-agent': 'glazing agent',
    'foaming-agent': 'foaming agent',
    'flour-treatment-agent': 'flour treatment agent',
    'firming-agent': 'firming agent',
    'bleaching-agent': 'bleaching agent',
    'packaging-gas': 'packaging gas',
  };
  for (final e in mappings.entries) {
    if (lower.contains(e.key)) return e.value;
  }
  return 'additive';
}

String? _readFlag(dynamic mapObj) {
  if (mapObj is! Map) return null;
  final raw = mapObj['en']?.toString().toLowerCase().trim();
  if (raw == 'yes' || raw == 'no' || raw == 'maybe') return raw;
  return null;
}

String? _extractExplicitAllergen(Map<String, dynamic> node) {
  for (final key in ['allergens', 'likely_allergens']) {
    final val = (node[key] as Map?)?['en']?.toString();
    if (val == null || val.isEmpty) continue;
    for (final part in val.split(',')) {
      final mapped = _mapOffAllergenTag(part.trim());
      if (mapped != null) return mapped;
    }
  }
  return null;
}

String? _mapOffAllergenTag(String tag) {
  final t = tag.toLowerCase().trim();
  switch (t) {
    case 'en:milk':
      return 'milk';
    case 'en:gluten':
      return 'gluten/wheat';
    case 'en:peanuts':
      return 'peanut';
    case 'en:nuts':
      return 'tree nuts';
    case 'en:eggs':
      return 'egg';
    case 'en:soybeans':
      return 'soy';
    case 'en:fish':
      return 'fish';
    case 'en:crustaceans':
    case 'en:molluscs':
      return 'shellfish';
    case 'en:sesame-seeds':
      return 'sesame';
    case 'en:mustard':
      return 'mustard';
    case 'en:celery':
      return 'celery';
    case 'en:lupin':
      return 'lupin';
    case 'en:sulphur-dioxide-and-sulphites':
      return 'sulphites';
    default:
      return null;
  }
}

String? _inferAllergenGroupFromName(String id) {
  if (_nonDairyExclusions.contains(id)) return null;
  const direct = <String, String>{
    'milk': 'milk',
    'cream': 'milk',
    'butter': 'milk',
    'cheese': 'milk',
    'ghee': 'milk',
    'curd': 'milk',
    'casein': 'milk',
    'lactose': 'milk',
    'skimmed milk powder': 'milk',
    'wheat': 'gluten/wheat',
    'wheat flour': 'gluten/wheat',
    'whole wheat flour': 'gluten/wheat',
    'peanuts': 'peanut',
    'peanut butter': 'peanut',
    'almonds': 'tree nuts',
    'cashews': 'tree nuts',
    'walnuts': 'tree nuts',
    'pistachios': 'tree nuts',
    'egg': 'egg',
    'soy': 'soy',
    'soybean oil': 'soy',
    'soy lecithin': 'soy',
    'sesame seeds': 'sesame',
    'tahini': 'sesame',
    'tahini paste': 'sesame',
    'mustard': 'mustard',
    'mustard flour': 'mustard',
  };
  return direct[id];
}

String? _findECodeInAliases(List<String> aliases) {
  final re = RegExp(r'^e\s*(\d{3,4}[a-z]*)$', caseSensitive: false);
  for (final a in aliases) {
    final m = re.firstMatch(a.trim());
    if (m != null) return m.group(1)!.toUpperCase();
  }
  return null;
}

String? _findInsCodeInAliases(List<String> aliases) {
  final re = RegExp(r'^ins\s*(\d{3,4}[a-z]*)$', caseSensitive: false);
  for (final a in aliases) {
    final m = re.firstMatch(a.trim());
    if (m != null) return m.group(1)!.toUpperCase();
  }
  return null;
}

String _humanizeTag(String tag) {
  final colon = tag.indexOf(':');
  final raw = colon >= 0 ? tag.substring(colon + 1) : tag;
  return raw.replaceAll('-', ' ').trim();
}

String _titleCase(String s) {
  if (s.isEmpty) return s;
  return s[0].toUpperCase() + s.substring(1);
}

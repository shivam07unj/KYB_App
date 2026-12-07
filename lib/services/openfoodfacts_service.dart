import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/search_result_model.dart';

/// OFFProduct
/// ──────────
/// Parsed wrapper around an OpenFoodFacts API product response, including
/// rule cross-check tags (`additives_tags`, `allergens_tags`,
/// `ingredients_analysis_tags`, `nova_group`, `nutriscore_grade`).
class OFFProduct {
  final String name;
  final String brand;
  final String? imageUrl;
  final String ingredientsText;
  final Map<String, dynamic> nutriments;
  final List<String> additivesTags;
  final List<String> allergensTags;
  final List<String> tracesTags;
  final List<String> ingredientsAnalysisTags;
  final List<String> ingredientsTags;
  final int? novaGroup;
  final String? nutriscoreGrade;
  final bool ingredientsNotInEnglish;

  const OFFProduct({
    required this.name,
    required this.brand,
    this.imageUrl,
    required this.ingredientsText,
    required this.nutriments,
    this.additivesTags = const [],
    this.allergensTags = const [],
    this.tracesTags = const [],
    this.ingredientsAnalysisTags = const [],
    this.ingredientsTags = const [],
    this.novaGroup,
    this.nutriscoreGrade,
    this.ingredientsNotInEnglish = false,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'brand': brand,
        'imageUrl': imageUrl,
        'ingredientsText': ingredientsText,
        'nutriments': nutriments,
        'additives_tags': additivesTags,
        'allergens_tags': allergensTags,
        'traces_tags': tracesTags,
        'ingredients_analysis_tags': ingredientsAnalysisTags,
        'ingredients_tags': ingredientsTags,
        if (novaGroup != null) 'nova_group': novaGroup,
        if (nutriscoreGrade != null) 'nutriscore_grade': nutriscoreGrade,
        if (ingredientsNotInEnglish) 'ingredients_not_in_english': true,
      };

  factory OFFProduct.fromJson(Map<String, dynamic> json) {
    return OFFProduct(
      name: json['name'] as String? ?? '',
      brand: json['brand'] as String? ?? '',
      imageUrl: json['imageUrl'] as String?,
      ingredientsText: json['ingredientsText'] as String? ?? '',
      nutriments: Map<String, dynamic>.from(json['nutriments'] as Map? ?? {}),
      additivesTags: List<String>.from(json['additives_tags'] as List? ?? []),
      allergensTags: List<String>.from(json['allergens_tags'] as List? ?? []),
      tracesTags: List<String>.from(json['traces_tags'] as List? ?? []),
      ingredientsAnalysisTags:
          List<String>.from(json['ingredients_analysis_tags'] as List? ?? []),
      ingredientsTags:
          List<String>.from(json['ingredients_tags'] as List? ?? []),
      novaGroup: (json['nova_group'] as num?)?.toInt(),
      nutriscoreGrade: json['nutriscore_grade'] as String?,
      ingredientsNotInEnglish:
          json['ingredients_not_in_english'] as bool? ?? false,
    );
  }
}

/// Cached OFF fallback lookup result for an individual unknown ingredient token.
class OffTokenLookup {
  final String token;
  final bool found;
  final List<String> additivesTags;
  final List<String> allergensTags;
  final List<String> ingredientsAnalysisTags;
  final List<String> ingredientsTags;
  final int? novaGroup;
  final String? nutriscoreGrade;

  const OffTokenLookup({
    required this.token,
    required this.found,
    this.additivesTags = const [],
    this.allergensTags = const [],
    this.ingredientsAnalysisTags = const [],
    this.ingredientsTags = const [],
    this.novaGroup,
    this.nutriscoreGrade,
  });

  Map<String, dynamic> toJson() => {
        'token': token,
        'found': found,
        'additives_tags': additivesTags,
        'allergens_tags': allergensTags,
        'ingredients_analysis_tags': ingredientsAnalysisTags,
        'ingredients_tags': ingredientsTags,
        if (novaGroup != null) 'nova_group': novaGroup,
        if (nutriscoreGrade != null) 'nutriscore_grade': nutriscoreGrade,
      };

  factory OffTokenLookup.fromJson(Map<String, dynamic> json) {
    return OffTokenLookup(
      token: json['token'] as String? ?? '',
      found: json['found'] as bool? ?? false,
      additivesTags: List<String>.from(json['additives_tags'] as List? ?? []),
      allergensTags: List<String>.from(json['allergens_tags'] as List? ?? []),
      ingredientsAnalysisTags:
          List<String>.from(json['ingredients_analysis_tags'] as List? ?? []),
      ingredientsTags:
          List<String>.from(json['ingredients_tags'] as List? ?? []),
      novaGroup: (json['nova_group'] as num?)?.toInt(),
      nutriscoreGrade: json['nutriscore_grade'] as String?,
    );
  }
}

/// Thrown when the requested barcode is not found in OpenFoodFacts.
class ProductNotFoundException implements Exception {
  final String barcode;
  ProductNotFoundException(this.barcode);

  @override
  String toString() => 'ProductNotFoundException: barcode $barcode not found '
      'in OpenFoodFacts database.';
}

/// OpenFoodFactsService
/// ────────────────────
/// Fetches product data and unknown-token metadata from the free Open Food Facts
/// API (ODbL, no API key required).
///
/// - Every network call is strictly capped at 8 seconds (`_timeout`).
/// - Barcode products & token lookups are cached locally in `SharedPreferences`
///   (`off_barcode_cache_v1` and `off_token_cache_v1`).
class OpenFoodFactsService {
  static const _baseUrl = 'https://world.openfoodfacts.org/api/v0/product';
  static const Duration networkTimeout = Duration(seconds: 8);
  static const _userAgent = 'KnowYourBite/1.0 (hackathon; contact via GitHub)';
  static const _barcodeCacheKey = 'off_barcode_cache_v1';
  static const _tokenCacheKey = 'off_token_cache_v1';
  static const _maxBarcodeCacheEntries = 50;
  static const _maxTokenCacheEntries = 200;
  static const _cacheTtlMs = 7 * 24 * 60 * 60 * 1000;

  final http.Client _client;

  /// Optionally inject a custom [http.Client] for testing.
  OpenFoodFactsService({http.Client? client})
      : _client = client ?? http.Client();

  /// Fetches [barcode] from local cache or OpenFoodFacts (8s network cap).
  ///
  /// Throws [ProductNotFoundException] when the product is missing.
  /// Falls back to stale cached data if offline / timed out.
  Future<OFFProduct> fetchByBarcode(
    String barcode, {
    bool forceRefresh = false,
  }) async {
    final cleanBarcode = barcode.trim();
    final cached = await _readBarcodeCache(cleanBarcode);
    if (!forceRefresh && cached != null && !cached.isExpired) {
      return cached.product;
    }

    final uri = Uri.parse('$_baseUrl/$cleanBarcode.json');

    late final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'User-Agent': _userAgent})
          .timeout(networkTimeout);
    } catch (e) {
      if (cached != null) return cached.product;
      throw Exception('OpenFoodFacts request failed: $e');
    }

    if (response.statusCode != 200) {
      if (cached != null) return cached.product;
      throw Exception(
          'OpenFoodFacts returned HTTP ${response.statusCode} for barcode $barcode.');
    }

    final Map<String, dynamic> body;
    try {
      body = json.decode(response.body) as Map<String, dynamic>;
    } catch (_) {
      if (cached != null) return cached.product;
      throw Exception(
          'OpenFoodFacts returned malformed JSON for barcode $barcode.');
    }

    final status = (body['status'] as num?)?.toInt() ?? 0;
    if (status != 1) {
      throw ProductNotFoundException(barcode);
    }

    final product = body['product'] as Map<String, dynamic>? ?? {};
    final lang = _str(product['lang'])?.toLowerCase();
    final ingredientsEn = _str(product['ingredients_text_en']);
    final rawIngredients = _str(product['ingredients_text']);
    final notInEnglish =
        ingredientsEn == null && rawIngredients != null && lang != null && lang != 'en';

    final parsed = OFFProduct(
      name: _str(product['product_name_en']) ??
          _str(product['product_name']) ??
          '',
      brand: _str(product['brands']) ?? '',
      imageUrl: _str(product['image_front_url']) ?? _str(product['image_url']),
      ingredientsText: ingredientsEn ?? (notInEnglish ? '' : (rawIngredients ?? '')),
      nutriments:
          Map<String, dynamic>.from(product['nutriments'] as Map? ?? {}),
      additivesTags: _strList(product['additives_tags']),
      allergensTags: _strList(product['allergens_tags']),
      tracesTags: _strList(product['traces_tags']),
      ingredientsAnalysisTags:
          _strList(product['ingredients_analysis_tags']),
      ingredientsTags: _strList(product['ingredients_tags']),
      novaGroup: _parseInt(product['nova_group']),
      nutriscoreGrade: _str(product['nutriscore_grade'])?.toUpperCase(),
      ingredientsNotInEnglish: notInEnglish,
    );

    await _writeBarcodeCache(cleanBarcode, parsed);
    return parsed;
  }

  /// Looks up a single unmatched ingredient [token] in local cache, then
  /// Open Food Facts (`cgi/search.pl`, capped at [timeout] <= 8s).
  /// Never throws; returns `null` when offline/timed out.
  Future<OffTokenLookup?> lookupUnknownToken(
    String token, {
    Duration timeout = networkTimeout,
  }) async {
    final norm = token.trim().toLowerCase();
    if (norm.length < 2) return null;

    final cached = await _readTokenCache(norm);
    if (cached != null && !cached.isExpired) {
      return cached.lookup;
    }

    final effectiveTimeout =
        timeout > networkTimeout ? networkTimeout : timeout;
    final slug = norm
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (slug.isEmpty) return null;

    final uri = Uri.parse('https://world.openfoodfacts.org/cgi/search.pl')
        .replace(queryParameters: {
      'tagtype_0': 'ingredients',
      'tag_contains_0': 'contains',
      'tag_0': 'en:$slug',
      'action': 'process',
      'json': '1',
      'page_size': '1',
      'fields':
          'additives_tags,allergens_tags,ingredients_analysis_tags,ingredients_tags,nova_group,nutriscore_grade',
    });

    try {
      final response = await _client
          .get(uri, headers: {'User-Agent': _userAgent})
          .timeout(effectiveTimeout);
      if (response.statusCode != 200) return cached?.lookup;

      final body = json.decode(response.body) as Map<String, dynamic>;
      final products = body['products'] as List<dynamic>? ?? [];
      if (products.isEmpty) {
        final miss = OffTokenLookup(token: norm, found: false);
        await _writeTokenCache(norm, miss);
        return miss;
      }

      final p = products.first as Map<String, dynamic>;
      final additives = _strList(p['additives_tags']);
      final allergens = _strList(p['allergens_tags']);
      final analysis = _strList(p['ingredients_analysis_tags']);
      final ings = _strList(p['ingredients_tags']);

      final tokenCode = RegExp(r'^(?:e|ins)\s*(\d{3,4}[a-z]?)$',
              caseSensitive: false)
          .firstMatch(norm)
          ?.group(1);

      // Keep only tags directly relevant to this queried token so unrelated
      // ingredients from the sample product never leak into attribution.
      final relevantAdditives = additives.where((t) {
        final low = t.toLowerCase();
        if (tokenCode != null) return low.endsWith(':e$tokenCode');
        return low.contains(slug);
      }).toList();

      final relevantIngredients = ings.where((t) {
        final low = t.toLowerCase();
        return low == 'en:$slug' || low.contains(slug);
      }).toList();

      final relevantAllergens = allergens.where((t) {
        final bare = t.toLowerCase().replaceFirst(RegExp(r'^[a-z]{2}:'), '');
        return bare == slug || bare.contains(slug) || slug.contains(bare);
      }).toList();

      final relevantAnalysis = analysis.where((t) {
        if (norm.contains('palm')) return t.toLowerCase().contains('palm');
        return false;
      }).toList();

      final lookup = OffTokenLookup(
        token: norm,
        found: relevantAdditives.isNotEmpty ||
            relevantIngredients.isNotEmpty ||
            relevantAllergens.isNotEmpty ||
            relevantAnalysis.isNotEmpty,
        additivesTags: relevantAdditives,
        allergensTags: relevantAllergens,
        ingredientsAnalysisTags: relevantAnalysis,
        ingredientsTags: relevantIngredients,
        novaGroup: _parseInt(p['nova_group']),
        nutriscoreGrade: _str(p['nutriscore_grade'])?.toUpperCase(),
      );

      await _writeTokenCache(norm, lookup);
      return lookup;
    } catch (_) {
      return cached?.lookup;
    }
  }

  /// Looks up a list of unmatched tokens within a single shared 8-second
  /// network budget (cache hits cost zero budget).
  Future<Map<String, OffTokenLookup>> lookupUnknownTokens(
    List<String> tokens, {
    int maxNetworkLookups = 4,
  }) async {
    final results = <String, OffTokenLookup>{};
    if (tokens.isEmpty) return results;

    final deadline = DateTime.now().add(networkTimeout);
    int networkCalls = 0;

    for (final rawToken in tokens) {
      final norm = rawToken.trim().toLowerCase();
      if (norm.length < 2 || results.containsKey(norm)) continue;

      final cached = await _readTokenCache(norm);
      if (cached != null && !cached.isExpired) {
        results[norm] = cached.lookup;
        continue;
      }

      if (networkCalls >= maxNetworkLookups) continue;
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= const Duration(milliseconds: 150)) break;

      networkCalls++;
      final fetched = await lookupUnknownToken(norm, timeout: remaining);
      if (fetched != null) {
        results[norm] = fetched;
      }
    }
    return results;
  }

  static const _searchFields =
      'code,product_name,product_name_en,brands,image_front_small_url,ingredients_text_en,lang,countries_tags,allergens_tags';

  final Map<String, List<SearchResultModel>> _searchSessionCache = {};

  /// Searches OpenFoodFacts for [query] in two passes:
  ///   1. Products sold in India (`countries_tags_en=india`), sorted by
  ///      popularity (`sort_by=unique_scans_n`), `page_size=40`.
  ///   2. If fewer than 6 usable English results, falls back to a global search
  ///      (`sort_by=unique_scans_n`, `page_size=40`) and merges unique codes.
  ///
  /// Retries once on transient 503/429 within the 8-second cap and caches
  /// session results to avoid redundant OFF calls.
  Future<List<SearchResultModel>> searchProducts(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final cacheKey = trimmed.toLowerCase();
    final cached = _searchSessionCache[cacheKey];
    if (cached != null) return cached;

    final deadline = DateTime.now().add(networkTimeout);

    // Pass 1: India-filtered popularity search
    final indiaResults =
        await _executeSearch(trimmed, indiaOnly: true, deadline: deadline);
    if (indiaResults.length >= 6) {
      _searchSessionCache[cacheKey] = indiaResults;
      return indiaResults;
    }

    // Pass 2: Global popularity fallback if < 6 usable India results
    final globalResults =
        await _executeSearch(trimmed, indiaOnly: false, deadline: deadline);
    final seenCodes = <String>{for (final r in indiaResults) r.code};
    final merged = <SearchResultModel>[...indiaResults];
    for (final r in globalResults) {
      if (seenCodes.add(r.code)) {
        merged.add(r);
      }
    }
    _searchSessionCache[cacheKey] = merged;
    return merged;
  }

  Future<List<SearchResultModel>> _executeSearch(
    String query, {
    required bool indiaOnly,
    required DateTime deadline,
  }) async {
    final params = <String, String>{
      'search_terms': query,
      'search_simple': '1',
      'action': 'process',
      'json': '1',
      'page_size': '40',
      'sort_by': 'unique_scans_n',
      'fields': _searchFields,
      if (indiaOnly) 'countries_tags_en': 'india',
    };
    final uri = Uri.parse('https://world.openfoodfacts.org/cgi/search.pl')
        .replace(queryParameters: params);

    http.Response? response;
    for (int attempt = 0; attempt < 2; attempt++) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= const Duration(milliseconds: 200)) {
        throw Exception(
          'Could not reach Open Food Facts within 8 seconds. Please check your connection and try again.',
        );
      }
      try {
        response = await _client
            .get(uri, headers: {'User-Agent': _userAgent})
            .timeout(remaining);
      } catch (_) {
        throw Exception(
          'Could not reach Open Food Facts within 8 seconds. Please check your connection and try again.',
        );
      }

      if (response.statusCode == 200) break;
      if ((response.statusCode == 503 || response.statusCode == 429) &&
          attempt == 0 &&
          deadline.difference(DateTime.now()) >
              const Duration(milliseconds: 800)) {
        await Future.delayed(const Duration(milliseconds: 400));
        continue;
      }
      if (response.statusCode == 503 || response.statusCode == 429) {
        throw Exception(
          'Open Food Facts is temporarily busy (${response.statusCode}). Please wait a moment and tap Try again.',
        );
      }
      throw Exception(
        'Open Food Facts search is temporarily unavailable (HTTP ${response.statusCode}).',
      );
    }

    try {
      final body = json.decode(response!.body) as Map<String, dynamic>;
      final products = body['products'] as List<dynamic>? ?? [];
      return products
          .whereType<Map<String, dynamic>>()
          .map(SearchResultModel.fromJson)
          .where((p) => p.isUsable)
          .toList();
    } catch (_) {
      throw Exception(
        'Received an unexpected response from Open Food Facts. Please try again.',
      );
    }
  }

  // ── Cache helpers ─────────────────────────────────────────────

  Future<({OFFProduct product, bool isExpired})?> _readBarcodeCache(
      String barcode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_barcodeCacheKey);
      if (raw == null || raw.isEmpty) return null;
      final map = json.decode(raw) as Map<String, dynamic>;
      final entry = map[barcode];
      if (entry is! Map<String, dynamic>) return null;
      final cachedAt = (entry['cachedAt'] as num?)?.toInt() ?? 0;
      final expired =
          DateTime.now().millisecondsSinceEpoch - cachedAt > _cacheTtlMs;
      final productMap = entry['product'] as Map<String, dynamic>?;
      if (productMap == null) return null;
      return (product: OFFProduct.fromJson(productMap), isExpired: expired);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeBarcodeCache(String barcode, OFFProduct product) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_barcodeCacheKey);
      final Map<String, dynamic> map = raw != null && raw.isNotEmpty
          ? Map<String, dynamic>.from(json.decode(raw) as Map)
          : {};
      map[barcode] = {
        'cachedAt': DateTime.now().millisecondsSinceEpoch,
        'product': product.toJson(),
      };
      if (map.length > _maxBarcodeCacheEntries) {
        final keys = map.keys.toList();
        for (int i = 0; i < map.length - _maxBarcodeCacheEntries; i++) {
          map.remove(keys[i]);
        }
      }
      await prefs.setString(_barcodeCacheKey, json.encode(map));
    } catch (_) {}
  }

  Future<({OffTokenLookup lookup, bool isExpired})?> _readTokenCache(
      String normToken) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_tokenCacheKey);
      if (raw == null || raw.isEmpty) return null;
      final map = json.decode(raw) as Map<String, dynamic>;
      final entry = map[normToken];
      if (entry is! Map<String, dynamic>) return null;
      final cachedAt = (entry['cachedAt'] as num?)?.toInt() ?? 0;
      final expired =
          DateTime.now().millisecondsSinceEpoch - cachedAt > _cacheTtlMs;
      final lookupMap = entry['lookup'] as Map<String, dynamic>?;
      if (lookupMap == null) return null;
      return (lookup: OffTokenLookup.fromJson(lookupMap), isExpired: expired);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeTokenCache(
      String normToken, OffTokenLookup lookup) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_tokenCacheKey);
      final Map<String, dynamic> map = raw != null && raw.isNotEmpty
          ? Map<String, dynamic>.from(json.decode(raw) as Map)
          : {};
      map[normToken] = {
        'cachedAt': DateTime.now().millisecondsSinceEpoch,
        'lookup': lookup.toJson(),
      };
      if (map.length > _maxTokenCacheEntries) {
        final keys = map.keys.toList();
        for (int i = 0; i < map.length - _maxTokenCacheEntries; i++) {
          map.remove(keys[i]);
        }
      }
      await prefs.setString(_tokenCacheKey, json.encode(map));
    } catch (_) {}
  }

  // ── Parsing helpers ───────────────────────────────────────────

  String? _str(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  int? _parseInt(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toInt();
    return num.tryParse(v.toString().trim())?.toInt();
  }

  List<String> _strList(dynamic v) {
    if (v is! List) return const [];
    return v
        .map((e) => e?.toString().trim() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
  }
}

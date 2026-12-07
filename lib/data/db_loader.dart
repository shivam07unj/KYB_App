import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import '../models/ingredient_model.dart';

/// IngredientDB
/// ────────────
/// Singleton that loads `assets/data/ingredients_extended.json` (curated DB
/// merged with Open Food Facts taxonomies — ODbL), with fallback to
/// `assets/data/merged_ingredients_final.json`.
///
/// Call `await IngredientDB().init()` once at app startup (main.dart).
/// After that, all getBy* methods are synchronous and O(1)/indexed.
class IngredientDB {
  // ── Singleton boilerplate ─────────────────────────────────────
  static final IngredientDB _instance = IngredientDB._internal();
  factory IngredientDB() => _instance;
  IngredientDB._internal();

  // ── Internal storage ──────────────────────────────────────────

  /// Raw JSON entries keyed by canonical ingredient name (lowercase).
  Map<String, dynamic> _db = {};

  /// Alias/code → canonical ingredient key mappings.
  /// Keys may be: "100", "e100", "ins100", "ins 100", "maida", "atta", etc.
  Map<String, String> _aliasMap = {};

  /// Inverted index from individual words → candidate multi-word DB keys
  /// for fast word-boundary fallback without O(N) regex compilation.
  Map<String, List<String>> _wordToKeys = {};

  bool _loaded = false;

  // ── Initialisation ────────────────────────────────────────────

  Future<void> init() async {
    if (_loaded) return;
    try {
      String raw;
      try {
        raw = await rootBundle
            .loadString('assets/data/ingredients_extended.json');
      } catch (_) {
        raw = await rootBundle
            .loadString('assets/data/merged_ingredients_final.json');
      }
      _db = json.decode(raw) as Map<String, dynamic>;
      _buildAliasMap();
      _loaded = true;
    } catch (e) {
      // Fail silently — DB will be empty; every ingredient becomes "unknown"
    }
  }

  bool get isLoaded => _loaded;
  int get entryCount => _db.length;

  // ── Alias-map construction ────────────────────────────────────

  void _buildAliasMap() {
    _aliasMap = {};
    _wordToKeys = {};

    // E-code regex: "E100", "E 100", "e100a"
    final eCodeRegex = RegExp(r'^(?:E|e)\s*(\d{3,4}[a-zA-Z]?)$');
    // INS-code regex: "INS 100", "INS100", "ins 100a"
    final insCodeRegex =
        RegExp(r'^INS\s*(\d{3,4}[a-zA-Z]?)$', caseSensitive: false);

    for (final entry in _db.entries) {
      final key = entry.key; // lowercase ingredient name
      final data = entry.value as Map<String, dynamic>;
      final aliases = List<String>.from(data['aliases'] as List? ?? []);

      // Index individual words in key for fast word-boundary fallback
      for (final w in key.split(RegExp(r'[^a-z0-9]+'))) {
        if (w.length >= 3) {
          _wordToKeys.putIfAbsent(w, () => []).add(key);
        }
      }

      // Index explicit e_number / ins_number fields if present
      final rawENum = (data['e_number'] as String?)?.trim();
      if (rawENum != null && rawENum.isNotEmpty) {
        final code = rawENum
            .toLowerCase()
            .replaceFirst(RegExp(r'^(?:e|ins)\s*'), '');
        if (code.isNotEmpty) {
          _aliasMap.putIfAbsent('e$code', () => key);
          _aliasMap.putIfAbsent(code, () => key);
        }
      }
      final rawInsNum = (data['ins_number'] as String?)?.trim();
      if (rawInsNum != null && rawInsNum.isNotEmpty) {
        final code = rawInsNum
            .toLowerCase()
            .replaceFirst(RegExp(r'^(?:e|ins)\s*'), '');
        if (code.isNotEmpty) {
          _aliasMap.putIfAbsent('ins$code', () => key);
          _aliasMap.putIfAbsent('ins $code', () => key);
          _aliasMap.putIfAbsent(code, () => key);
        }
      }

      for (final alias in aliases) {
        final trimmed = alias.trim();
        if (trimmed.isEmpty) continue;
        final lower = trimmed.toLowerCase();

        // Store lowercased alias → key (curated key wins if exact collision),
        // skipping known mis-aliases like "sunflower lecithin" under "soy lecithin".
        if (!(key == 'soy lecithin' && lower == 'sunflower lecithin')) {
          _aliasMap.putIfAbsent(lower, () => key);
        }

        // E-code: e.g. "E100" → store "e100", "100"
        final eMatch = eCodeRegex.firstMatch(trimmed);
        if (eMatch != null) {
          final numPart = eMatch.group(1)!.toLowerCase(); // "100"
          _aliasMap.putIfAbsent('e$numPart', () => key);
          _aliasMap.putIfAbsent(numPart, () => key);
        }

        // INS-code: e.g. "INS 100" → store "ins100", "ins 100", "100"
        final insMatch = insCodeRegex.firstMatch(trimmed);
        if (insMatch != null) {
          final numPart = insMatch.group(1)!.toLowerCase(); // "100"
          _aliasMap.putIfAbsent('ins$numPart', () => key);
          _aliasMap.putIfAbsent('ins $numPart', () => key);
          _aliasMap.putIfAbsent(numPart, () => key);
        }
      }
    }
  }

  // ── Public lookup methods ─────────────────────────────────────

  /// Look up by exact ingredient name (case-insensitive).
  IngredientModel? getByName(String name) {
    final key = name.toLowerCase().trim();
    final data = _db[key];
    if (data == null) return null;
    return IngredientModel.fromJson(data as Map<String, dynamic>);
  }

  /// Look up by numeric E-code or INS-code (e.g. "100", "E100", "INS100").
  IngredientModel? getByCode(String code) {
    final normalised = _normaliseCode(code);
    final key = _aliasMap[normalised];
    if (key == null) return null;
    return getByName(key);
  }

  /// Look up by any alias string (with O(1) exact/alias + indexed fallback).
  IngredientModel? getByAlias(String alias) {
    final lower = alias.toLowerCase().trim();
    if (lower.isEmpty) return null;

    // 0. Exact canonical key ALWAYS beats alias entries
    if (_db.containsKey(lower)) return getByName(lower);

    // 1. Direct alias-map hit
    final direct = _aliasMap[lower];
    if (direct != null) return getByName(direct);

    // Avoid matching plant milks / non-dairy butters / negations as dairy or allergens
    const compoundExclusions = {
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
      'sunflower lecithin',
    };
    if (compoundExclusions.contains(lower) ||
        RegExp(r'[\s-]free$').hasMatch(lower)) {
      return null;
    }

    // Strip inline "<allergen>-free" qualifiers before sub-phrase fallback
    // so "gluten-free oats" cannot match "gluten".
    final sanitized = lower
        .replaceAll(RegExp(r'\b[a-z]+[\s-]+free\b'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (sanitized.isEmpty) return null;
    if (sanitized != lower) {
      final sanitizedDirect = _db.containsKey(sanitized)
          ? sanitized
          : _aliasMap[sanitized];
      if (sanitizedDirect != null) return getByName(sanitizedDirect);
    }

    // Do not strip additive-class phrases like "berry flavouring" or
    // "synthetic colour" down to a single base food word ("berry") via fallback.
    final isAdditivePhrase = RegExp(
      r'\b(?:flavou?r(?:ing)?s?|colou?r(?:ing|ant)?s?|emulsifiers?|preservatives?|sweeteners?|stabili[sz]ers?|thickeners?|antioxidants?)\b',
    ).hasMatch(sanitized);

    // 2. Contiguous multi-word n-gram sub-phrase lookup inside `sanitized`
    //    e.g. "fortified wheat flour" -> tries "fortified wheat", "wheat flour", etc.
    final words = sanitized
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (!isAdditivePhrase && words.length > 1) {
      for (int len = words.length - 1; len >= 1; len--) {
        for (int start = 0; start <= words.length - len; start++) {
          final phrase = words.sublist(start, start + len).join(' ');
          if (phrase.length < 3) continue;
          if (_db.containsKey(phrase)) return getByName(phrase);
          final aliasKey = _aliasMap[phrase];
          if (aliasKey != null) return getByName(aliasKey);
        }
      }
    }

    // 3. Indexed word-boundary fallback: e.g. alias "wheat" matches key "whole wheat"
    //    only checking candidate keys that share a word with `sanitized`.
    if (!isAdditivePhrase && sanitized.length >= 3 && words.isNotEmpty) {
      final candidateKeys = <String>{};
      for (final w in words) {
        if (w.length < 3) continue;
        final list = _wordToKeys[w];
        if (list != null) candidateKeys.addAll(list);
      }
      final aliasBoundary = RegExp('\\b${RegExp.escape(sanitized)}\\b');
      for (final key in candidateKeys) {
        if (key.length < 3) continue;
        final keyBoundary = RegExp('\\b${RegExp.escape(key)}\\b');
        if (keyBoundary.hasMatch(sanitized) || aliasBoundary.hasMatch(key)) {
          return getByName(key);
        }
      }
    }

    return null;
  }

  /// Returns every ingredient in the database.
  List<IngredientModel> getAll() => _db.values
      .map((v) => IngredientModel.fromJson(v as Map<String, dynamic>))
      .toList();

  // ── Private helpers ───────────────────────────────────────────

  /// Normalise a code string for alias-map key lookup.
  /// "E 100" → "e100", "INS100" → "ins100", "100" → "100"
  String _normaliseCode(String raw) {
    final t = raw.trim().toLowerCase().replaceAll(' ', '');
    return t;
  }
}

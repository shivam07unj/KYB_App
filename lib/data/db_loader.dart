import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import '../models/ingredient_model.dart';

/// IngredientDB
/// ────────────
/// Singleton that loads the 723-entry merged_ingredients_final.json asset
/// into memory on first call to init(), then provides fast lookup by name,
/// E-code, INS code, and alias.
///
/// Call await IngredientDB().init() once at app startup (main.dart).
/// After that, all getBy* methods are synchronous.

class IngredientDB {
  // ── Singleton boilerplate ─────────────────────────────────────
  static final IngredientDB _instance = IngredientDB._internal();
  factory IngredientDB() => _instance;
  IngredientDB._internal();

  // ── Internal storage ──────────────────────────────────────────

  /// Raw JSON entries keyed by ingredient name (lowercase)
  Map<String, dynamic> _db = {};

  /// Alias/code → ingredient key mappings
  /// Keys may be: "100", "e100", "ins100", "ins 100", "yellow 5", etc.
  Map<String, String> _aliasMap = {};

  bool _loaded = false;

  // ── Initialisation ────────────────────────────────────────────

  Future<void> init() async {
    if (_loaded) return;
    try {
      final String raw = await rootBundle
          .loadString('assets/data/merged_ingredients_final.json');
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
    // E-code regex: "E100", "E 100", "e100a"
    final eCodeRegex = RegExp(r'^(?:E|e)\s*(\d{3,4}[a-zA-Z]?)$');
    // INS-code regex: "INS 100", "INS100", "ins 100a"
    final insCodeRegex = RegExp(r'^INS\s*(\d{3,4}[a-zA-Z]?)$',
        caseSensitive: false);

    for (final entry in _db.entries) {
      final key = entry.key; // lowercase ingredient name
      final data = entry.value as Map<String, dynamic>;
      final aliases = List<String>.from(data['aliases'] as List? ?? []);

      for (final alias in aliases) {
        final trimmed = alias.trim();
        final lower = trimmed.toLowerCase();

        // Store lowercased alias → key (for plain-text alias matching)
        _aliasMap[lower] = key;

        // E-code: e.g. "E100" → store "e100", "100"
        final eMatch = eCodeRegex.firstMatch(trimmed);
        if (eMatch != null) {
          final numPart = eMatch.group(1)!.toUpperCase(); // "100"
          _aliasMap['e${numPart.toLowerCase()}'] = key; // "e100"
          _aliasMap[numPart.toLowerCase()] = key; // "100"
          _aliasMap['e$numPart'] = key; // "E100" (uppercase)
        }

        // INS-code: e.g. "INS 100" → store "ins100", "100"
        final insMatch = insCodeRegex.firstMatch(trimmed);
        if (insMatch != null) {
          final numPart = insMatch.group(1)!.toUpperCase(); // "100"
          _aliasMap['ins${numPart.toLowerCase()}'] = key; // "ins100"
          _aliasMap['ins $numPart'.toLowerCase()] = key; // "ins 100"
          // Numeric only — only overwrite if not already mapped by e-code
          _aliasMap.putIfAbsent(numPart.toLowerCase(), () => key);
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

  /// Look up by any alias string (falls back to fuzzy contains check).
  IngredientModel? getByAlias(String alias) {
    final lower = alias.toLowerCase().trim();

    // 1. Direct alias-map hit
    final direct = _aliasMap[lower];
    if (direct != null) return getByName(direct);

    // 2. Fuzzy: DB key ⊂ alias or alias ⊂ DB key
    for (final key in _db.keys) {
      if (key.length >= 3 &&
          (key.contains(lower) || lower.contains(key))) {
        return getByName(key);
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
    return t; // already lowercase with spaces removed
  }
}

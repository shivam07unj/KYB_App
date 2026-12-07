import '../data/db_loader.dart';
import '../models/ingredient_model.dart';

/// IngredientParser
/// ────────────────
/// Parses a raw ingredients text string (from a food label or OCR result)
/// into matched IngredientModel entries and a list of unrecognised tokens.
///
/// Strategy:
///   1. Strip only cross-contamination advisory clauses ("may contain ...",
///      "traces of ...", "made in a facility ..."), which are handled by
///      AllergenDetector on the untouched raw text.
///   2. Preserve parenthesised sub-ingredient lists (e.g.
///      "chocolate (sugar, cocoa butter, milk solids)") by turning brackets
///      into separators and stripping leading "contains:" prefixes.
///   3. Extract E/INS codes first (highest confidence).
///   4. Split remaining text by commas → try exact name & alias lookups.
///   5. Anything unresolved goes to unmatched list.

class IngredientParser {
  final IngredientDB _db;

  IngredientParser(this._db);

  static final RegExp _advisoryClauseRegex = RegExp(
    r'\b(?:may\s+contain(?:\s+traces\s+of)?|traces\s+of|(?:made|manufactured|processed|packed)\s+in\s+a\s+facility\s+(?:that\s+)?(?:handles|processes|uses))\b[^.;)]*',
    caseSensitive: false,
  );

  static final RegExp _containsPrefixRegex = RegExp(
    r'^\s*(?:contains|includes|allergens?)\s*:?\s*',
    caseSensitive: false,
  );

  static final RegExp _freeFromClaimRegex = RegExp(
    r'(?:^[\w\s/-]+[\s-]free$|^(?:no|without|free\s+from)\s+)',
    caseSensitive: false,
  );

  static final RegExp _inlineFreeQualifierRegex = RegExp(
    r'\b(?:[a-z]+[\s-]+free|(?:no|without|free\s+from)\s+[a-z]+)\b',
    caseSensitive: false,
  );

  static final Set<String> _sectionHeadings = {
    'soup', 'powder', 'seasoning', 'sauce', 'topping', 'noodle', 'base',
  };
  static final Set<String> _functionalClasses = {
    'acidity regulator', 'thickener', 'stabilizer', 'emulsifier',
    'antioxidant', 'flavour enhancer', 'colour', 'preservative',
    'raising agent', 'humectant', 'firming agent',
  };
  static final RegExp _functionalClassPrefix = RegExp(
    r'^(?:acidity\s+regulator|thickener|stabilizer|emulsifier|antioxidant|flavour\s+enhancer|colour|preservative|raising\s+agent|humectant|firming\s+agent)(?:\s+\([^)]*\))?\s*$',
    caseSensitive: false,
  );

  ParseResult parse(String rawText) {
    if (rawText.trim().isEmpty) {
      return const ParseResult(matched: [], unmatched: []);
    }

    final List<IngredientModel> matched = [];
    final List<String> unmatched = [];

    // ── Step 1: Normalise without deleting parenthesised ingredients ─
    String text = rawText.toLowerCase();
    // Remove advisory cross-contamination statements so they aren't treated as
    // definite ingredients (AllergenDetector parses them from untouched rawText).
    text = text.replaceAll(_advisoryClauseRegex, ',');
    // Expand parenthesised sub-ingredient lists into comma-separated tokens.
    text = text.replaceAll(RegExp(r'[{}\[\]()]'), ',');
    // Remove sentence-ending periods (e.g. after items) while keeping decimals.
    text = text.replaceAllMapped(
      RegExp(r'([a-z])\.([a-z])'),
      (m) => '${m[1]} ${m[2]}',
    );
    text = text.replaceAll(RegExp(r'\.(?!\d)'), ',');
    // Replace common non-comma separators with commas.
    text = text.replaceAll(RegExp(r'[*•–—\|;:]'), ',');
    // Collapse multiple spaces / newlines.
    text = text.replaceAll(RegExp(r'\s+'), ' ');

    // ── Step 2: Parse tokens in label order (preserving top-3 positions) ─
    final codeRegex =
        RegExp(r'\b(?:e|ins)\s*(\d{3,4}[a-z]?)\b', caseSensitive: false);

    final matchedIds = <String>{};
    final unmatchedKeys = <String>{};
    final tokens = text.split(',');

    for (final token in tokens) {
      var clean = token
          .replaceFirst(_containsPrefixRegex, '')
          .replaceAll(RegExp(r'\b\d+(?:\.\d+)?%'), '')
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ');

      if (clean.isEmpty || clean.length < 3) continue;

      // These are section labels or functional class descriptors, not
      // ingredients. Their parenthesized contents remain separate tokens.
      final normalized = _normalizePlural(clean);
      if (_sectionHeadings.contains(normalized)) continue;
      if (_functionalClasses.contains(normalized) ||
          _functionalClassPrefix.hasMatch(normalized)) continue;
      if (RegExp(r'^\d+(\.\d+)?%?$').hasMatch(clean)) continue;
      if (_freeFromClaimRegex.hasMatch(clean)) continue;
      // Strip inline free-from qualifiers (e.g. "gluten-free oats" -> "oats",
      // "dairy-free chocolate" -> "chocolate") so the negated noun isn't matched.
      clean = clean
          .replaceAll(_inlineFreeQualifierRegex, ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (clean.isEmpty || clean.length < 3) continue;

      final codeMatches = codeRegex.allMatches(clean).toList();
      if (codeMatches.isNotEmpty) {
        final nameOnly = clean
            .replaceAll(codeRegex, '')
            .trim()
            .replaceAll(RegExp(r'\s+'), ' ');
        if (nameOnly.isNotEmpty && nameOnly.length >= 3) {
          final byName = _lookupByNameOrAlias(nameOnly);
          if (byName != null && !matchedIds.contains(byName.id)) {
            matched.add(byName);
            matchedIds.add(byName.id);
          }
        }
        for (final match in codeMatches) {
          final numPart = match.group(1)!.toLowerCase();
          final ingredient = _db.getByCode('e$numPart') ??
              _db.getByCode(numPart) ??
              _db.getByCode('ins$numPart');
          if (ingredient != null) {
            if (!matchedIds.contains(ingredient.id)) {
              matched.add(ingredient);
              matchedIds.add(ingredient.id);
            }
          } else {
          final unknownCode = match.group(0)!.trim();
          if (unmatchedKeys.add(unknownCode.toLowerCase())) {
            unmatched.add(unknownCode);
          }
          }
        }
        continue;
      }

      final byName = _lookupByNameOrAlias(clean);
      if (byName != null) {
        if (!matchedIds.contains(byName.id)) {
          matched.add(byName);
          matchedIds.add(byName.id);
        }
      } else {
        if (!clean.contains(RegExp(r'\d'))) {
          if (unmatchedKeys.add(normalized)) unmatched.add(normalized);
        }
      }
    }

    return ParseResult(matched: matched, unmatched: unmatched);
  }

  IngredientModel? _lookupByNameOrAlias(String token) {
    final normalized = _normalizePlural(token);
    final direct = _db.getByName(normalized) ?? _db.getByAlias(normalized);
    if (direct != null) return direct;
    if (token.contains('-')) {
      final unhyphenated = token.replaceAll('-', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      return _db.getByName(unhyphenated) ?? _db.getByAlias(unhyphenated);
    }
    return null;
  }

  String _normalizePlural(String token) {
    final value = token.trim().toLowerCase();
    if (value == 'lecithins') return 'lecithin';
    if (value == 'carbonates') return 'carbonate';
    return value;
  }
}

/// Result of a parse operation.
class ParseResult {
  final List<IngredientModel> matched;
  final List<String> unmatched;

  const ParseResult({required this.matched, required this.unmatched});
}

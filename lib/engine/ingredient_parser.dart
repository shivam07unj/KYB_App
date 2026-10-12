import '../data/db_loader.dart';
import '../models/ingredient_model.dart';

/// IngredientParser
/// ────────────────
/// Parses a raw ingredients text string (from a food label or OCR result)
/// into matched IngredientModel entries and a list of unrecognised tokens.
///
/// Strategy:
///   1. Normalise: lowercase, strip parentheses, replace bullet chars with commas
///   2. Extract E/INS codes first (highest confidence)
///   3. Split remaining text by commas → try exact name & alias lookups
///   4. Anything unresolved goes to unmatched list

class IngredientParser {
  final IngredientDB _db;

  IngredientParser(this._db);

  ParseResult parse(String rawText) {
    if (rawText.trim().isEmpty) {
      return ParseResult(matched: [], unmatched: []);
    }

    final List<IngredientModel> matched = [];
    final List<String> unmatched = [];

    // ── Step 1: Normalise ────────────────────────────────────────
    String text = rawText.toLowerCase();
    // Remove parenthesised content (e.g. "(may contain traces of nuts)")
    text = text.replaceAll(RegExp(r'\(.*?\)'), ' ');
    // Handle "noise" from OCR or fast typing: convert dots/dashes between letters to spaces,
    // but keep them if they look like part of a number (e.g. 0.5%)
    text = text.replaceAllMapped(RegExp(r'([a-z])[\.\-]([a-z])'), (m) => '${m[1]} ${m[2]}');
    // Replace common non-comma separators with commas
    text = text.replaceAll(RegExp(r'[*•–—\|;]'), ',');
    // Collapse multiple spaces / newlines
    text = text.replaceAll(RegExp(r'\s+'), ' ');

    // ── Step 2: Extract E-codes and INS-codes ────────────────────
    // Match patterns like "E100", "e 100a", "INS 100", "ins100"
    final codeRegex =
        RegExp(r'\b(?:e|ins)\s*(\d{3,4}[a-z]?)\b', caseSensitive: false);

    final matchedIds = <String>{};

    for (final match in codeRegex.allMatches(text)) {
      final numPart = match.group(1)!.toLowerCase(); // e.g. "100"
      // Try "e100" first, then just the numeric part
      final ingredient = _db.getByCode('e$numPart') ??
          _db.getByCode(numPart) ??
          _db.getByCode('ins$numPart');
      if (ingredient != null && !matchedIds.contains(ingredient.id)) {
        matched.add(ingredient);
        matchedIds.add(ingredient.id);
      }
    }

    // ── Step 3: Split by comma and try name/alias lookup ─────────
    final tokens = text.split(',');

    for (final token in tokens) {
      final clean = token.trim().replaceAll(RegExp(r'\s+'), ' ');

      // Skip tokens that are too short or purely numeric
      if (clean.isEmpty || clean.length < 3) continue;
      if (RegExp(r'^\d+(\.\d+)?%?$').hasMatch(clean)) continue;

      // Skip if already captured via code regex above
      // (the token probably just contains the code inline)
      final containsCode = codeRegex.hasMatch(clean);
      if (containsCode) {
        // Still try a name lookup on the surrounding text after stripping codes
        final nameOnly = clean
            .replaceAll(codeRegex, '')
            .trim()
            .replaceAll(RegExp(r'\s+'), ' ');
        if (nameOnly.isNotEmpty && nameOnly.length >= 3) {
          final byName = _db.getByName(nameOnly) ?? _db.getByAlias(nameOnly);
          if (byName != null && !matchedIds.contains(byName.id)) {
            matched.add(byName);
            matchedIds.add(byName.id);
          }
        }
        continue;
      }

      // Try exact name match, then alias match
      final byName = _db.getByName(clean) ?? _db.getByAlias(clean);
      if (byName != null) {
        if (!matchedIds.contains(byName.id)) {
          matched.add(byName);
          matchedIds.add(byName.id);
        }
      } else {
        // Only add to unmatched if it looks like an ingredient (no digits)
        if (!clean.contains(RegExp(r'\d'))) {
          unmatched.add(clean);
        }
      }
    }

    return ParseResult(matched: matched, unmatched: unmatched);
  }
}

/// Result of a parse operation.
class ParseResult {
  final List<IngredientModel> matched;
  final List<String> unmatched;

  const ParseResult({required this.matched, required this.unmatched});
}

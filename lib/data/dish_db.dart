import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import '../models/dish_model.dart';

/// DishDB
/// ──────
/// Loads `assets/data/dishes.json` into memory (called at startup in `main.dart`
/// and awaited before opening the Meal picker) and provides fuzzy dish name +
/// alias search (`search(query)` and `findBestMatch(name)`).
class DishDB {
  static final DishDB _instance = DishDB._internal();
  factory DishDB() => _instance;
  DishDB._internal();

  List<DishModel> _dishes = [];
  bool _loaded = false;

  Future<void> init() async {
    if (_loaded) return;
    try {
      final raw = await rootBundle.loadString('assets/data/dishes.json');
      final decoded = json.decode(raw) as List<dynamic>;
      final parsed = <DishModel>[];
      for (int i = 0; i < decoded.length; i++) {
        try {
          parsed.add(DishModel.fromJson(decoded[i] as Map<String, dynamic>));
        } catch (e, st) {
          debugPrint('DishDB: failed to parse dish at index $i: $e\n$st');
        }
      }
      _dishes = parsed;
      _loaded = true;
      debugPrint('DishDB: loaded ${_dishes.length} dishes from assets/data/dishes.json');
    } catch (e, st) {
      debugPrint('DishDB.init failed to load assets/data/dishes.json: $e\n$st');
      _dishes = [];
    }
  }

  bool get isLoaded => _loaded;
  int get count => _dishes.length;

  List<DishModel> getAll() => List.unmodifiable(_dishes);

  /// Searches dishes by [query] with fuzzy matching on dish names and aliases.
  /// Returns all dishes when [query] is empty.
  List<DishModel> search(String query) {
    final norm = _normalize(query);
    if (norm.isEmpty) return List.unmodifiable(_dishes);

    final scored = <({DishModel dish, int score})>[];
    for (final dish in _dishes) {
      final score = _matchScore(dish, norm);
      if (score > 0) {
        scored.add((dish: dish, score: score));
      }
    }

    scored.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      if (cmp != 0) return cmp;
      return a.dish.name.compareTo(b.dish.name);
    });
    return scored.map((e) => e.dish).toList();
  }

  /// Returns the highest-scoring fuzzy match for [dishName], or `null` if none.
  DishModel? findBestMatch(String dishName) {
    final results = search(dishName);
    return results.isEmpty ? null : results.first;
  }

  int _matchScore(DishModel dish, String query) {
    final candidates = [
      _normalize(dish.name),
      ...dish.aliases.map(_normalize),
    ];

    int best = 0;
    for (int idx = 0; idx < candidates.length; idx++) {
      final cand = candidates[idx];
      if (cand.isEmpty) continue;
      final isPrimary = idx == 0;
      final weight = isPrimary ? 10 : 0;

      if (cand == query) return 1000 + weight;
      if (cand.startsWith(query)) {
        best = math.max(best, 800 + weight);
        continue;
      }
      if (cand.contains(query)) {
        best = math.max(best, 600 + weight);
        continue;
      }

      // Multi-word token matching & fuzzy Levenshtein on individual words/phrases
      final queryTokens = query.split(' ').where((t) => t.isNotEmpty).toList();
      final candTokens = cand.split(' ').where((t) => t.isNotEmpty).toList();
      int tokenHits = 0;
      int tokenQuality = 0;
      for (final qt in queryTokens) {
        if (candTokens.any((ct) => ct == qt)) {
          tokenHits++;
          tokenQuality += 100;
          continue;
        }
        if (candTokens.any((ct) => ct.startsWith(qt))) {
          tokenHits++;
          tokenQuality += 80;
          continue;
        }
        if (candTokens.any((ct) => ct.contains(qt))) {
          tokenHits++;
          tokenQuality += 65;
          continue;
        }
        if (qt.length >= 4) {
          int? bestDist;
          for (final ct in candTokens) {
            final d = _levenshtein(qt, ct);
            if (d <= 2 && (bestDist == null || d < bestDist)) {
              bestDist = d;
            }
          }
          if (bestDist != null) {
            tokenHits++;
            tokenQuality += (45 - bestDist * 15);
          }
        }
      }
      if (queryTokens.isNotEmpty && tokenHits == queryTokens.length) {
        best = math.max(best, 400 + tokenQuality + weight);
        continue;
      }

      // Whole-phrase Levenshtein for minor typos (e.g. "masla dosa", "vada pao")
      if (query.length >= 4) {
        final maxDist = query.length >= 8 ? 3 : 2;
        final dist = _levenshtein(query, cand);
        if (dist <= maxDist) {
          best = math.max(best, 350 - dist * 40 + weight);
        }
      }
    }
    return best;
  }

  static String _normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static int _levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final prev = List<int>.generate(b.length + 1, (i) => i);
    final curr = List<int>.filled(b.length + 1, 0);

    for (int i = 0; i < a.length; i++) {
      curr[0] = i + 1;
      for (int j = 0; j < b.length; j++) {
        final cost = a.codeUnitAt(i) == b.codeUnitAt(j) ? 0 : 1;
        curr[j + 1] = math.min(
          math.min(curr[j] + 1, prev[j + 1] + 1),
          prev[j] + cost,
        );
      }
      for (int j = 0; j <= b.length; j++) {
        prev[j] = curr[j];
      }
    }
    return prev[b.length];
  }
}

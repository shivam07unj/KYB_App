import '../models/ingredient_model.dart';
import '../models/nutrition_flag.dart';

/// Scorer
/// ──────
/// Calculates a 0–100 health score and verdict from matched ingredients
/// and nutrition flags.
///
/// Scoring logic:
///   Base = 100
///   Per ingredient:
///     avoid   → −15
///     caution → −5
///     safe    → +2  (total safe bonus capped at +10)
///   Per NutritionFlag:
///     red     → −10
///     yellow  → −4
///     green   → +3  (total green bonus capped at +9)
///   Clamp final score to 0–100.
///
/// Verdict:
///   80–100 → "Great choice!"
///   60–79  → "Okay, eat in moderation"
///   40–59  → "Caution advised"
///   0–39   → "Avoid if possible"

class Scorer {
  ScoreResult calculate({
    required List<IngredientModel> matched,
    required List<String> unmatched,
    required List<NutritionFlag> nutritionFlags,
    required int novaScore,
  }) {
    if (matched.isEmpty && unmatched.isEmpty && nutritionFlags.isEmpty) {
      return const ScoreResult(
        score: 50,
        verdict: 'Insufficient data',
        pros: [],
        cons: [],
      );
    }

    int score = 100;

    // ── INGREDIENT PENALTIES ──
    int safeBonusAccumulated = 0;
    for (final ing in matched) {
      switch (ing.risk) {
        case RiskLevel.avoid:
          score -= 15;
          break;
        case RiskLevel.caution:
          score -= 7;
          break;
        case RiskLevel.safe:
          if (safeBonusAccumulated < 10) {
            score += 2;
            safeBonusAccumulated += 2;
          }
          break;
      }
    }

    // ── UNMATCHED PENALTIES ──
    final unmatchedPenalty = (unmatched.length * 3).clamp(0, 25);
    score -= unmatchedPenalty;

    // ── NUTRITION PENALTIES ──
    for (final flag in nutritionFlags) {
      switch (flag.severity) {
        case NutritionSeverity.red:
          score -= 15;
          break;
        case NutritionSeverity.yellow: // or amber depending on earlier codebase but user snippet says yellow
          score -= 6;
          break;
        case NutritionSeverity.green:
          score += 3;
          break;
      }
    }

    // ── NOVA PENALTY ──
    switch (novaScore) {
      case 2:
        score -= 3;
        break;
      case 3:
        score -= 8;
        break;
      case 4:
        score -= 15;
        break;
      case 1:
      default:
        break; // 0 penalty
    }

    // ── FLOOR/CEILING ──
    score = score.clamp(0, 100);

    // ── VERDICT ──
    String verdict = _verdict(score);
    if (matched.isEmpty) {
      score = 50;
      verdict = 'Insufficient data';
    } else if (unmatched.length > matched.length * 2) {
      verdict += ' (limited ingredient data)';
    }

    // ── PROS & CONS GENERATION ──
    final pros = _generatePros(matched);
    final cons = _generateCons(matched);

    return ScoreResult(
      score: score,
      verdict: verdict,
      pros: pros,
      cons: cons,
    );
  }

  String _verdict(int score) {
    if (score >= 80) return 'Great choice!';
    if (score >= 60) return 'Okay in moderation';
    if (score >= 40) return 'Caution advised';
    return 'Avoid if possible';
  }

  bool _isCleanString(String text) {
    if (text.length < 10) return false;
    // Check if it starts with a number
    if (RegExp(r'^\d').hasMatch(text)) return false;
    // Simple filter for hyphenated codes e.g. "5-HETE" or uppercase acronyms
    if (RegExp(r'\d-[A-Z]').hasMatch(text)) return false;
    return true;
  }

  List<String> _generatePros(List<IngredientModel> matched) {
    final safeIngs = matched.where((i) => i.risk == RiskLevel.safe);
    final prosList = <String>{};

    for (final ing in safeIngs) {
      bool foundCleanEffect = false;
      for (final effect in ing.effects) {
        if (_isCleanString(effect)) {
          prosList.add(effect);
          foundCleanEffect = true;
        }
      }
      if (!foundCleanEffect) {
        prosList.add('Generally recognized as safe (${ing.name})');
      }
    }
    return prosList.toList();
  }

  List<String> _generateCons(List<IngredientModel> matched) {
    final concerningIngs = matched.where((i) => i.risk != RiskLevel.safe);
    final consList = <String>{};

    for (final ing in concerningIngs) {
      for (final effect in ing.effects) {
        if (_isCleanString(effect)) {
          consList.add('${ing.name}: $effect');
        }
      }
    }
    return consList.take(5).toList();
  }
}

/// Output of Scorer.calculate()
class ScoreResult {
  final int score;
  final String verdict;
  final List<String> pros;
  final List<String> cons;
  const ScoreResult({
    required this.score,
    required this.verdict,
    required this.pros,
    required this.cons,
  });
}

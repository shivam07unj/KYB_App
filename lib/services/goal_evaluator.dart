import '../models/analysis_result.dart';
import '../models/user_profile_model.dart';
import 'allergy_checker.dart';
import 'nutrition_calculator.dart';

enum EvaluationStatus {
  positive,
  good,
  consideration,
  warning,
  insufficientInformation,
}

class GoalEvaluationResult {
  final EvaluationStatus status;
  final String goalLabel;
  final int? personalizedScore;
  final String scoreExplanation;
  final String summaryHeadline;
  final List<String> positiveHighlights;
  final List<String> considerations;
  final List<String> suggestions;
  final Map<String, int> dailyContributionPct;

  const GoalEvaluationResult({
    required this.status,
    required this.goalLabel,
    required this.personalizedScore,
    required this.scoreExplanation,
    required this.summaryHeadline,
    required this.positiveHighlights,
    required this.considerations,
    required this.suggestions,
    required this.dailyContributionPct,
  });
}

/// Deterministic goal-aware meal evaluation engine.
/// Evaluates calories, protein, carbs, fats, fibre, and micronutrients
/// in the context of the user's specific goal and daily targets.
class GoalEvaluator {
  static GoalEvaluationResult evaluate({
    required AnalysisResult analysis,
    required UserProfileModel profile,
    required MealNutritionSnapshot meal,
    required DailyNutritionTargets? targets,
    required AllergyCheckReport allergyReport,
  }) {
    final goal = profile.effectiveGoal;
    final goalLower = goal.toLowerCase();

    // Insufficient data guard — never silently treat missing values as zero
    if (!meal.hasAnyNutrition && analysis.ingredients.isEmpty) {
      return GoalEvaluationResult(
        status: EvaluationStatus.insufficientInformation,
        goalLabel: goal,
        personalizedScore: null,
        scoreExplanation:
            'Both ingredient and nutritional values are missing, so a reliable personalized score cannot be computed.',
        summaryHeadline: 'Insufficient information to evaluate this meal for $goal.',
        positiveHighlights: const [],
        considerations: const [
          'Nutrition and ingredient values are unavailable for this item.',
        ],
        suggestions: const [
          'Scan the nutrition label or enter ingredients manually for a personalized evaluation.',
        ],
        dailyContributionPct: const {},
      );
    }

    final positives = <String>[];
    final considerations = <String>[];
    final suggestions = <String>[];
    final contributionPct = <String, int>{};

    // Contribution toward daily targets (only when both meal metric and target exist)
    if (targets != null) {
      if (meal.caloriesKcal != null && targets.calorieTargetKcal > 0) {
        contributionPct['Calories'] =
            ((meal.caloriesKcal! / targets.calorieTargetKcal) * 100).round();
      }
      if (meal.proteinG != null && targets.proteinTargetG > 0) {
        contributionPct['Protein'] =
            ((meal.proteinG! / targets.proteinTargetG) * 100).round();
      }
      if (meal.fatG != null && targets.fatTargetG > 0) {
        contributionPct['Fat'] =
            ((meal.fatG! / targets.fatTargetG) * 100).round();
      }
      if (meal.fiberG != null && targets.fiberTargetG > 0) {
        contributionPct['Fibre'] =
            ((meal.fiberG! / targets.fiberTargetG) * 100).round();
      }
    }

    int score = analysis.healthScore;
    final scoreFactors = <String>['Base food quality: ${analysis.healthScore}/100'];

    final kcal = meal.caloriesKcal;
    final protein = meal.proteinG;
    final fat = meal.fatG;
    final fiber = meal.fiberG;
    final sodium = meal.sodiumMg;
    final sugars = meal.sugarsG;
    final calShare = contributionPct['Calories'];
    final protShare = contributionPct['Protein'];
    final fatShare = contributionPct['Fat'];

    // ── Goal-Specific Deterministic Logic ──────────────────────────
    if (goalLower.contains('muscle')) {
      if (protein != null) {
        if (protein >= 18 || (protShare != null && protShare >= 20)) {
          positives.add(
              'Provides a strong protein contribution (${protein.toStringAsFixed(1)} g${protShare != null ? ', ~$protShare% of your daily target' : ''}) for muscle building.');
          score += 8;
          scoreFactors.add('+8 strong protein alignment');
        } else if (protein >= 10) {
          positives.add(
              'Contributes moderate protein (${protein.toStringAsFixed(1)} g) toward your daily target.');
          score += 3;
          scoreFactors.add('+3 moderate protein');
        } else {
          considerations.add(
              'Protein is relatively low (${protein.toStringAsFixed(1)} g) for a muscle-building goal.');
          suggestions.add(
              'Pair this meal with a protein-rich side such as paneer, tofu, curd, eggs, or lentils.');
          score -= 8;
          scoreFactors.add('-8 low protein for muscle goal');
        }
      }

      if (fat != null && (fat >= 20 || (fatShare != null && fatShare >= 40))) {
        considerations.add(
            'Estimated fat (${fat.toStringAsFixed(1)} g${fatShare != null ? ', ~$fatShare% of daily allowance' : ''}) is relatively high relative to your remaining daily fat allowance.');
        if (protein != null && protein >= 12) {
          suggestions.add(
              'Consider a leaner preparation or lighter cooking oil if you want to keep daily fat lower while preserving protein.');
        }
      }
      if (kcal != null && calShare != null && calShare >= 45) {
        considerations.add(
            'Uses a substantial share (~$calShare%) of your estimated daily calorie target.');
      }
    } else if (goalLower.contains('loss')) {
      if (kcal != null) {
        if (calShare != null && calShare <= 30) {
          positives.add(
              'Calorie contribution (~${kcal.toStringAsFixed(0)} kcal, ~$calShare% of daily target) fits comfortably within a weight-loss plan.');
          score += 5;
          scoreFactors.add('+5 calorie-aligned portion');
        } else if ((calShare != null && calShare >= 40) || kcal >= 550) {
          considerations.add(
              'Estimated calories (~${kcal.toStringAsFixed(0)} kcal${calShare != null ? ', ~$calShare% of daily target' : ''}) are relatively high for a single serving.');
          suggestions.add(
              'Consider adjusting portion size or balancing lighter meals later in the day while keeping protein and vegetables.');
          score -= 7;
          scoreFactors.add('-7 high calorie share for weight loss');
        }
      }
      if (protein != null && protein >= 12) {
        positives.add(
            'Good protein content (${protein.toStringAsFixed(1)} g) supports satiety.');
        score += 4;
        scoreFactors.add('+4 satiety protein');
      }
      if (fiber != null && fiber >= 4) {
        positives.add(
            'Contains helpful dietary fibre (${fiber.toStringAsFixed(1)} g) for fullness.');
        score += 4;
        scoreFactors.add('+4 satiety fibre');
      }
      // Contextual fat note — never automatically label fats unhealthy
      if (fat != null && kcal != null && kcal >= 500 && fat >= 22) {
        considerations.add(
            'Fat (${fat.toStringAsFixed(1)} g) contributes to the higher calorie density of this serving.');
      }
    } else if (goalLower.contains('gain')) {
      if (kcal != null && kcal >= 350) {
        positives.add(
            'Provides meaningful energy (~${kcal.toStringAsFixed(0)} kcal) toward your weight-gain target.');
        score += 5;
        scoreFactors.add('+5 useful energy density');
      }
      if (protein != null && protein >= 12) {
        positives.add(
            'Includes solid protein (${protein.toStringAsFixed(1)} g) to support quality weight gain.');
        score += 5;
        scoreFactors.add('+5 protein quality');
      } else if (protein != null && protein < 8) {
        considerations.add(
            'Energy comes with relatively low protein (${protein.toStringAsFixed(1)} g).');
        suggestions.add(
            'Add a nutrient-dense protein source (e.g. nuts, seeds, dairy, or legumes) for balanced weight gain.');
      }
      if (sugars != null && sugars >= 18) {
        considerations.add(
            'High added/total sugars (${sugars.toStringAsFixed(1)} g) — prioritize whole-food energy over refined sugars.');
        score -= 5;
        scoreFactors.add('-5 excess sugar');
      }
    } else if (goalLower.contains('improved') || goalLower.contains('nutrition')) {
      if (fiber != null && fiber >= 4) {
        positives.add(
            'Strong dietary fibre (${fiber.toStringAsFixed(1)} g) supports micronutrient and gut health.');
        score += 5;
        scoreFactors.add('+5 fibre density');
      } else if (fiber != null && fiber < 2) {
        considerations.add('Low dietary fibre (${fiber.toStringAsFixed(1)} g).');
        suggestions.add('Add vegetables, whole grains, or legumes to boost fibre.');
      }
      if (protein != null && protein >= 10) {
        positives.add('Balanced protein (${protein.toStringAsFixed(1)} g).');
      }
    } else {
      // Weight maintenance / General fitness
      if (protein != null && protein >= 12) {
        positives.add(
            'Good protein balance (${protein.toStringAsFixed(1)} g) for everyday fitness.');
        score += 4;
        scoreFactors.add('+4 balanced protein');
      }
      if (fiber != null && fiber >= 4) {
        positives.add('Helpful fibre contribution (${fiber.toStringAsFixed(1)} g).');
        score += 3;
        scoreFactors.add('+3 fibre contribution');
      }
    }

    // Shared micronutrient context (only when measured)
    if (sodium != null && sodium >= 700) {
      considerations.add(
          'Sodium is elevated (~${sodium.toStringAsFixed(0)} mg) in this serving.');
      suggestions.add('Balance sodium intake across your remaining meals today.');
      score -= 4;
      scoreFactors.add('-4 elevated sodium');
    }
    if (!meal.hasAnyNutrition) {
      considerations.add(
          'Detailed calorie and macronutrient values are unavailable for this item.');
    }

    // Allergy / Intolerance priority override
    if (allergyReport.hasCriticalAllergy) {
      score = score.clamp(0, 25);
      scoreFactors.add('Capped at 25 due to detected user allergen');
    }

    final finalScore = score.clamp(0, 100);

    final EvaluationStatus status;
    if (allergyReport.hasCriticalAllergy ||
        allergyReport.alerts.any((a) => a.kind == RestrictionKind.intolerance)) {
      status = EvaluationStatus.warning;
    } else if (!meal.hasAnyNutrition && analysis.ingredients.isEmpty) {
      status = EvaluationStatus.insufficientInformation;
    } else if (finalScore >= 75 && considerations.isEmpty) {
      status = EvaluationStatus.positive;
    } else if (finalScore >= 65) {
      status = EvaluationStatus.good;
    } else {
      status = EvaluationStatus.consideration;
    }

    final headline = allergyReport.hasCriticalAllergy
        ? 'Allergen alert: do not consume this item.'
        : _buildHeadline(goal, positives, considerations, suggestions);

    return GoalEvaluationResult(
      status: status,
      goalLabel: goal,
      personalizedScore: finalScore,
      scoreExplanation: scoreFactors.join(' • '),
      summaryHeadline: headline,
      positiveHighlights: positives,
      considerations: considerations,
      suggestions: suggestions,
      dailyContributionPct: contributionPct,
    );
  }

  static String _buildHeadline(
    String goal,
    List<String> positives,
    List<String> considerations,
    List<String> suggestions,
  ) {
    if (positives.isNotEmpty && considerations.isNotEmpty) {
      return 'Fits parts of your $goal goal, with a few considerations to keep in mind.';
    }
    if (positives.isNotEmpty) {
      return 'Well aligned with your $goal goal.';
    }
    if (considerations.isNotEmpty) {
      return 'Mixed fit for your $goal goal — review the considerations below.';
    }
    return 'Evaluated in the context of your $goal goal.';
  }
}

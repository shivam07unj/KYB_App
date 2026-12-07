import '../models/analysis_result.dart';
import '../models/user_profile_model.dart';
import 'allergy_checker.dart';
import 'goal_evaluator.dart';
import 'nutrition_calculator.dart';

class MealEvaluationReport {
  final MealNutritionSnapshot nutrition;
  final DailyNutritionTargets? dailyTargets;
  final AllergyCheckReport allergyReport;
  final GoalEvaluationResult goalEvaluation;

  const MealEvaluationReport({
    required this.nutrition,
    required this.dailyTargets,
    required this.allergyReport,
    required this.goalEvaluation,
  });

  EvaluationStatus get overallStatus => allergyReport.hasCriticalAllergy
      ? EvaluationStatus.warning
      : goalEvaluation.status;
}

/// Orchestrates deterministic meal evaluation by combining:
///   1. [NutritionCalculator] (targets & meal snapshot without treating null as 0)
///   2. [AllergyChecker] (allergies, intolerances, foods to avoid, uncertainty)
///   3. [GoalEvaluator] (goal-aware scoring, insights, and suggestions)
class MealRecommendationService {
  static MealEvaluationReport evaluate({
    required AnalysisResult analysis,
    required UserProfileModel profile,
  }) {
    final targets = NutritionCalculator.computeDailyTargets(profile);
    final meal = NutritionCalculator.extractMealSnapshot(analysis);
    final rawText = [
      ...analysis.ingredients.map((i) => i.name),
      ...analysis.unknownIngredients,
    ].join(', ');

    final allergyReport = AllergyChecker.evaluate(
      profile: profile,
      ingredients: analysis.ingredients,
      unknownIngredients: analysis.unknownIngredients,
      rawText: rawText,
      productName: analysis.productName,
      isMealEstimate: analysis.isMealEstimate,
    );

    final goalEvaluation = GoalEvaluator.evaluate(
      analysis: analysis,
      profile: profile,
      meal: meal,
      targets: targets,
      allergyReport: allergyReport,
    );

    return MealEvaluationReport(
      nutrition: meal,
      dailyTargets: targets,
      allergyReport: allergyReport,
      goalEvaluation: goalEvaluation,
    );
  }
}

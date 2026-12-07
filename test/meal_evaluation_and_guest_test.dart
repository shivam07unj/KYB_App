import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/models/analysis_result.dart';
import 'package:kyb_app/models/ingredient_model.dart';
import 'package:kyb_app/models/user_profile_model.dart';
import 'package:kyb_app/models/verdict.dart';
import 'package:kyb_app/screens/auth/onboarding_screen.dart';
import 'package:kyb_app/screens/profile/profile_screen.dart';
import 'package:kyb_app/services/allergy_checker.dart';
import 'package:kyb_app/services/analysis_service.dart';
import 'package:kyb_app/services/goal_evaluator.dart';
import 'package:kyb_app/services/meal_recommendation_service.dart';
import 'package:kyb_app/services/user_profile_service.dart';

void main() {
  final service = UserProfileService();
  Map<String, dynamic>? remoteRow;
  Map<String, dynamic>? lastPatch;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'test-anon-key',
    );
    await IngredientDB().init();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    remoteRow = null;
    lastPatch = null;
    service.resetForTesting();
    await service.clearAll();
  });

  tearDown(() {
    service.resetForTesting();
  });

  test('1, 2, 3: Authenticated user partial weight update sends minimal patch & persists',
      () async {
    service.configureForTesting(
      uidProvider: () => 'auth-user-1',
      emailProvider: () => 'auth@example.com',
      remoteFetch: (uid) async =>
          remoteRow != null && remoteRow!['id'] == uid ? remoteRow : null,
      remoteUpsert: (data) async {
        remoteRow = Map<String, dynamic>.from(data);
      },
      remoteUpdate: (uid, patch) async {
        lastPatch = Map<String, dynamic>.from(patch);
        remoteRow = {...?remoteRow, ...patch};
      },
    );

    await service.saveProfile(
      UserProfileModel(
        name: 'Aarav',
        age: 26,
        gender: 'Male',
        weightKg: 75,
        heightCm: 175,
        dietType: 'Vegetarian',
        allergies: const ['Peanuts'],
        activityLevel: 'Moderately active',
        goalType: 'Muscle building',
        strictnessLabel: 'Balanced',
        onboardingCompleted: true,
      ),
    );

    final updated = await service.patchProfile((c) => c.copyWith(weightKg: 72));
    expect(updated.weightKg, 72);
    expect(updated.bmi, 23.5);
    expect(lastPatch, isNotNull);
    expect(lastPatch!.containsKey('weight_kg'), isTrue);
    expect(lastPatch!.containsKey('bmi'), isTrue);
    expect(lastPatch!.containsKey('diet_type'), isFalse);
    expect(lastPatch!.containsKey('allergies'), isFalse);

    // Simulated refresh
    service.clearCache();
    final reloaded = await service.getProfile(forceRefresh: true);
    expect(reloaded!.weightKg, 72);
    expect(reloaded.dietType, 'Vegetarian');
    expect(reloaded.allergies, ['Peanuts']);
    expect(reloaded.onboardingCompleted, true);
  });

  testWidgets('6, 7: Guest users see Sign in to personalize instead of Edit and cannot update profiles',
      (WidgetTester tester) async {
    service.configureForTesting(uidProvider: () => null);

    await expectLater(
      service.patchProfile((c) => c.copyWith(weightKg: 70)),
      throwsStateError,
    );

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ProfileScreen())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in to personalize'), findsWidgets);
    expect(find.text('Edit'), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(
        home: OnboardingScreen(mode: OnboardingMode.editSection, editStep: 0),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sign in to personalize your profile'), findsOneWidget);
  });

  test('8, 9, 10: Same meal produces goal-specific insights (Muscle building vs Weight loss) & contextual fat',
      () {
    final meal = AnalysisService().analyze(
      ingredientsText: 'paneer, whole wheat roti, olive oil, spinach',
      nutriments: const {
        'energy-kcal_100g': 290,
        'proteins_100g': 11.5,
        'carbohydrates_100g': 22.0,
        'fat_100g': 11.0,
        'fiber_100g': 3.0,
        'sodium_100g': 0.25,
      },
      productName: 'Paneer Wrap',
      isMealEstimate: true,
      mealPortionG: 200,
    );

    final muscleUser = UserProfileModel(
      age: 26,
      gender: 'Male',
      weightKg: 70,
      heightCm: 175,
      activityLevel: 'Moderately active',
      goalType: 'Muscle building',
    );
    final lossUser = UserProfileModel(
      age: 26,
      gender: 'Male',
      weightKg: 70,
      heightCm: 175,
      activityLevel: 'Lightly active',
      goalType: 'Weight loss',
    );

    final muscleReport = MealRecommendationService.evaluate(
      analysis: meal,
      profile: muscleUser,
    );
    final lossReport = MealRecommendationService.evaluate(
      analysis: meal,
      profile: lossUser,
    );

    expect(
      muscleReport.goalEvaluation.positiveHighlights.join(' ').toLowerCase(),
      contains('muscle'),
    );
    expect(
      lossReport.goalEvaluation.considerations.join(' ').toLowerCase(),
      contains('calorie'),
    );
    expect(muscleReport.goalEvaluation.summaryHeadline,
        isNot(equals(lossReport.goalEvaluation.summaryHeadline)));
  });

  test('11, 12: Caffeine intolerance & Peanut allergy trigger dedicated alerts',
      () {
    final profile = UserProfileModel(
      allergies: const ['Peanuts'],
      foodIntolerances: const ['Caffeine'],
      goalType: 'General fitness',
    );

    final coffeeAnalysis = AnalysisService().analyze(
      ingredientsText: 'roasted coffee beans, water, milk',
      nutriments: const {'energy-kcal_100g': 45},
      productName: 'Iced Latte',
    );
    final coffeeReport = MealRecommendationService.evaluate(
      analysis: coffeeAnalysis,
      profile: profile,
    );
    expect(
      coffeeReport.allergyReport.alerts.any(
        (a) =>
            a.kind == RestrictionKind.intolerance &&
            a.explanation.toLowerCase().contains('caffeine'),
      ),
      isTrue,
    );

    final peanutAnalysis = AnalysisService().analyze(
      ingredientsText: 'roasted groundnuts, salt, sugar',
      nutriments: const {'energy-kcal_100g': 560, 'proteins_100g': 24},
      productName: 'Peanut Chikki',
    );
    final peanutReport = MealRecommendationService.evaluate(
      analysis: peanutAnalysis,
      profile: profile,
    );
    expect(peanutReport.allergyReport.hasCriticalAllergy, isTrue);
    expect(peanutReport.overallStatus, EvaluationStatus.warning);
    expect(peanutReport.goalEvaluation.personalizedScore!, lessThanOrEqualTo(25));
  });

  test('13, 14: Unknown/missing ingredients & missing nutrition return safe uncertainty status',
      () {
    final profile = UserProfileModel(
      allergies: const ['Peanuts'],
      goalType: 'Weight loss',
    );

    const emptyAnalysis = AnalysisResult(
      productName: 'Unknown Dish',
      brand: '',
      ingredients: <IngredientModel>[],
      unknownIngredients: <String>[],
      nutritionFlags: [],
      nutriments: <String, dynamic>{},
      warnings: <String>[],
      healthScore: 50,
      verdict: Verdict.caution,
      verdictReasons: <String>[],
      pros: <String>[],
      cons: <String>[],
    );

    final report = MealRecommendationService.evaluate(
      analysis: emptyAnalysis,
      profile: profile,
    );
    expect(report.overallStatus, EvaluationStatus.insufficientInformation);
    expect(report.goalEvaluation.personalizedScore, isNull);
    expect(report.allergyReport.hasUncertainty, isTrue);
    expect(report.allergyReport.verificationNote.toLowerCase(),
        contains('cannot be verified'));
  });
}

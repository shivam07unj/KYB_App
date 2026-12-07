import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/engine/personalizer.dart';
import 'package:kyb_app/models/analysis_result.dart';
import 'package:kyb_app/models/user_profile_model.dart';
import 'package:kyb_app/models/verdict.dart';
import 'package:kyb_app/screens/auth/onboarding_screen.dart';
import 'package:kyb_app/screens/profile/profile_screen.dart';
import 'package:kyb_app/services/analysis_service.dart';
import 'package:kyb_app/services/profile_calculator.dart';
import 'package:kyb_app/services/user_profile_service.dart';

void main() {
  final service = UserProfileService();
  Map<String, dynamic>? remoteRow;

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
    service.configureForTesting(
      uidProvider: () => 'user-123',
      emailProvider: () => 'user@example.com',
      remoteFetch: (uid) async =>
          remoteRow != null && remoteRow!['id'] == uid ? remoteRow : null,
      remoteUpsert: (data) async {
        remoteRow = Map<String, dynamic>.from(data);
      },
    );
    await service.clearAll();
  });

  tearDown(() {
    service.resetForTesting();
  });

  test('1, 2, 6, 8: Full profile persistence, logout/login reload, BMI & optional fields',
      () async {
    final profile = UserProfileModel(
      name: 'Aarav',
      age: 26,
      gender: 'Male',
      weightKg: 70,
      heightCm: 175,
      dietType: 'Vegetarian',
      preferredCuisines: const ['Indian', 'Gujarati'],
      allergies: const ['Peanuts'],
      foodIntolerances: const ['Lactose'],
      foodsToAvoid: const ['Palm oil'],
      mealsPerDay: 3,
      activityLevel: 'Moderately active',
      dailySteps: '8,000–12,000',
      goalType: 'Muscle building',
      strictnessLabel: 'Balanced',
      strictness: 50,
      onboardingCompleted: true,
    );

    await service.saveProfile(profile);
    expect(remoteRow?['onboarding_completed'], true);
    expect(remoteRow?['bmi'], 22.9);

    // Simulate logout & fresh login
    await service.clearAll();
    final reloaded = await service.getProfile(forceRefresh: true);
    expect(reloaded, isNotNull);
    expect(reloaded!.name, 'Aarav');
    expect(reloaded.bmi, 22.9);
    expect(reloaded.preferredCuisines, ['Indian', 'Gujarati']);
    expect(reloaded.foodIntolerances, ['Lactose']);
    expect(reloaded.foodsToAvoid, ['Palm oil']);
    expect(reloaded.targetWeightKg, isNull); // optional remained empty
    expect(reloaded.onboardingCompleted, true);
  });

  test('4, 5, 6: patchProfile updates weight & BMI without erasing other sections or restarting onboarding',
      () async {
    await service.saveProfile(
      UserProfileModel(
        name: 'Meera',
        age: 30,
        gender: 'Female',
        weightKg: 65,
        heightCm: 165,
        dietType: 'Vegan',
        allergies: const ['Soy'],
        activityLevel: 'Lightly active',
        goalType: 'Improved nutrition',
        strictnessLabel: 'Strict',
        strictness: 85,
        onboardingCompleted: true,
      ),
    );

    final updated = await service.patchProfile((current) {
      return current.copyWith(weightKg: 60);
    });

    expect(updated.weightKg, 60);
    expect(updated.bmi, 22.0);
    expect(updated.dietType, 'Vegan');
    expect(updated.allergies, ['Soy']);
    expect(updated.activityLevel, 'Lightly active');
    expect(updated.goalType, 'Improved nutrition');
    expect(updated.onboardingCompleted, true);
  });

  test('10: Personalizer & ProfileCalculator consume intolerances, foodsToAvoid, dietType, and meal nutrition',
      () {
    final profile = UserProfileModel(
      name: 'Riya',
      age: 28,
      gender: 'Female',
      weightKg: 58,
      heightCm: 162,
      dietType: 'Vegan',
      allergies: const ['Peanuts'],
      foodIntolerances: const ['Lactose'],
      foodsToAvoid: const ['Palm oil'],
      activityLevel: 'Moderately active',
      goalType: 'Muscle building',
      strictnessLabel: 'Balanced',
      strictness: 50,
      onboardingCompleted: true,
    );

    final analysis = AnalysisService().analyze(
      ingredientsText: 'wheat flour, palm oil, milk solids',
      nutriments: const {
        'energy-kcal_100g': 450,
        'proteins_100g': 8.0,
        'carbohydrates_100g': 60.0,
        'fat_100g': 18.0,
        'fiber_100g': 3.5,
        'sodium_100g': 0.7,
        'sugars_100g': 18.0,
      },
      productName: 'Test Snack',
      userProfile: profile,
      isMealEstimate: true,
    );

    final reasons = analysis.verdictReasons.join(' | ').toLowerCase();
    expect(reasons, contains('intolerance'));
    expect(reasons, contains('foods to avoid'));
    expect(reasons, contains('vegan'));

    final energy = ProfileCalculator.estimateDailyEnergy(profile);
    expect(energy, isNotNull);
    expect(energy!.maintenanceKcal, greaterThan(1500));

    final summary = ProfileCalculator.evaluateMealForProfile(analysis, profile);
    expect(summary.caloriesPer100g, 450);
    expect(summary.percentOfDailyEstimate, isNotNull);
    expect(summary.safetyDisclaimer, contains('Never assume'));
  });

  testWidgets('3, 9: Section edit mode prepopulates values and preserves data on cancel',
      (WidgetTester tester) async {
    final initial = UserProfileModel(
      name: 'Kiran',
      age: 27,
      gender: 'Male',
      weightKg: 75,
      heightCm: 175,
      dietType: 'Vegetarian',
      allergies: const ['Eggs'],
      activityLevel: 'Moderately active',
      goalType: 'Weight maintenance',
      strictnessLabel: 'Balanced',
      onboardingCompleted: true,
    );
    await service.saveProfile(initial);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).push(
                  MaterialPageRoute(
                    builder: (_) => OnboardingScreen(
                      mode: OnboardingMode.editSection,
                      editStep: 0,
                      initialProfile: initial,
                    ),
                  ),
                );
              },
              child: const Text('Open Edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Physical Profile'), findsOneWidget);
    expect(find.text('Kiran'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    final afterCancel = await service.getProfile(forceRefresh: true);
    expect(afterCancel!.weightKg, 75);
    expect(afterCancel.onboardingCompleted, true);
  });

  testWidgets('4, 5, 6: Section edit mode updates weight & BMI without restarting onboarding or erasing other sections',
      (WidgetTester tester) async {
    final initial = UserProfileModel(
      name: 'Kiran',
      age: 27,
      gender: 'Male',
      weightKg: 75,
      heightCm: 175,
      dietType: 'Vegetarian',
      allergies: const ['Eggs'],
      activityLevel: 'Moderately active',
      goalType: 'Weight maintenance',
      strictnessLabel: 'Balanced',
      onboardingCompleted: true,
    );
    await service.saveProfile(initial);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).push(
                  MaterialPageRoute(
                    builder: (_) => OnboardingScreen(
                      mode: OnboardingMode.editSection,
                      editStep: 0,
                      initialProfile: initial,
                    ),
                  ),
                );
              },
              child: const Text('Open Edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Edit'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Current Weight (kg)'),
      '70',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    final afterSave = await service.getProfile(forceRefresh: true);
    expect(afterSave!.weightKg, 70);
    expect(afterSave.bmi, 22.9);
    expect(afterSave.dietType, 'Vegetarian');
    expect(afterSave.allergies, ['Eggs']);
    expect(afterSave.onboardingCompleted, true);
  });

  testWidgets('7: Step 4 dynamically displays goal-specific follow-up questions',
      (WidgetTester tester) async {
    final initial = UserProfileModel(
      name: 'Neha',
      age: 25,
      weightKg: 62,
      heightCm: 165,
      goalType: 'Weight maintenance',
      onboardingCompleted: true,
    );
    await service.saveProfile(initial);

    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(
          mode: OnboardingMode.editSection,
          editStep: 3,
          initialProfile: initial,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Weight loss'));
    await tester.pumpAndSettle();
    expect(find.text('Weight Loss Details'), findsOneWidget);
    expect(find.text('Preferred Progress Pace'), findsOneWidget);

    await tester.tap(find.text('Muscle building'));
    await tester.pumpAndSettle();
    expect(find.text('Training Experience'), findsOneWidget);
    expect(find.text('Fitness Priorities'), findsOneWidget);
  });

  testWidgets('ProfileScreen displays upgraded dashboard sections with Edit actions',
      (WidgetTester tester) async {
    await service.saveProfile(
      UserProfileModel(
        name: 'Dev',
        age: 29,
        gender: 'Male',
        weightKg: 72,
        heightCm: 178,
        dietType: 'Jain',
        allergies: const ['Peanuts'],
        activityLevel: 'Very active',
        goalType: 'General fitness',
        strictnessLabel: 'Strict',
        onboardingCompleted: true,
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Diet & Food Preferences'), findsOneWidget);
    expect(find.text('Allergies, Intolerances & Conditions'), findsOneWidget);
    expect(find.text('Activity & Lifestyle'), findsOneWidget);
    expect(find.text('Primary Goal & Strictness'), findsOneWidget);
    expect(find.text('Edit'), findsWidgets);
  });
}

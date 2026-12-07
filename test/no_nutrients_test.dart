import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/engine/ingredient_parser.dart';
import 'package:kyb_app/engine/nutrition_analyzer.dart';
import 'package:kyb_app/models/nutrition_flag.dart';
import 'package:kyb_app/models/personal_warning.dart';
import 'package:kyb_app/models/user_profile_model.dart';
import 'package:kyb_app/models/verdict.dart';
import 'package:kyb_app/screens/product/product_result_screen.dart';
import 'package:kyb_app/services/analysis_service.dart';
import 'package:kyb_app/services/api_service.dart';
import 'package:kyb_app/services/user_profile_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final analyzer = NutritionAnalyzer();
  final analysisService = AnalysisService();
  final profileService = UserProfileService();

  setUpAll(() async {
    await IngredientDB().init();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    profileService.resetForTesting();
  });

  tearDown(() {
    profileService.resetForTesting();
  });

  group('1. NutritionAnalyzer string parsing and availability', () {
    test('parses string numbers via num.tryParse and sets available=true', () {
      final res = analyzer.analyze({
        'sugars_100g': '22.5',
        'sodium_100g': ' 0.7 ',
        'fat_100g': '12',
        'saturated-fat_100g': '6.2',
      });

      expect(res.available, isTrue);
      expect(res.flags, hasLength(4));
      expect(res.flags[0].value, 22.5);
      expect(res.flags[0].severity, NutritionSeverity.red);
      expect(res.flags[1].value, 0.7);
      expect(res.flags[1].severity, NutritionSeverity.red);
      expect(res.flags[2].value, 12.0);
      expect(res.flags[2].severity, NutritionSeverity.yellow);
      expect(res.flags[3].value, 6.2);
      expect(res.flags[3].severity, NutritionSeverity.red);
    });

    test('returns available=false when nutriments is null, empty, or unparseable', () {
      expect(analyzer.analyze(null).available, isFalse);
      expect(analyzer.analyze(null).flags, isEmpty);

      expect(analyzer.analyze({}).available, isFalse);
      expect(analyzer.analyze({}).flags, isEmpty);

      final invalid = analyzer.analyze({
        'sugars_100g': 'N/A',
        'sodium_100g': '',
        'energy-kcal_100g': 200,
      });
      expect(invalid.available, isFalse);
      expect(invalid.flags, isEmpty);
    });
  });

  group('2. Position-weighted ingredient proxies when nutrition is unavailable', () {
    test('top-3 proxy is strong (Avoid) and position 4+ proxy is weaker (Caution)', () {
      final diabetes = UserProfileModel(healthConditions: ['diabetes']);

      final top3 = analysisService.analyze(
        ingredientsText: 'Water, sugar, oats, rice',
        nutriments: null,
        userProfile: diabetes,
      );
      expect(top3.nutritionAvailable, isFalse);
      expect(top3.personalWarnings.single.severity, WarningSeverity.avoid);
      expect(top3.personalWarnings.single.estimatedFromIngredients, isTrue);
      expect(top3.personalWarnings.single.reason, contains('estimated from ingredients'));

      final later = analysisService.analyze(
        ingredientsText: 'Water, oats, rice, sugar',
        nutriments: null,
        userProfile: diabetes,
      );
      expect(later.personalWarnings.single.severity, WarningSeverity.caution);
      expect(later.personalWarnings.single.estimatedFromIngredients, isTrue);
    });

    test('E-code position is preserved in ingredient order (position 4 E211 -> Caution, not Avoid)', () {
      final parsed = IngredientParser(IngredientDB()).parse('Water, oats, rice, E211');
      expect(parsed.matched.map((e) => e.name).toList(), [
        'Water',
        'Oats',
        'Rice',
        'Sodium Benzoate',
      ]);

      final htn = analysisService.analyze(
        ingredientsText: 'Water, oats, rice, E211',
        nutriments: null,
        userProfile: UserProfileModel(healthConditions: ['hypertension']),
      );
      expect(htn.personalWarnings.single.target, 'Sodium Benzoate');
      expect(htn.personalWarnings.single.severity, WarningSeverity.caution);
      expect(htn.personalWarnings.single.estimatedFromIngredients, isTrue);
    });
  });

  group('4. Verdict floor rule when nutrition is unavailable', () {
    test('verdict cannot be Safe when condition proxy fires without nutrition', () {
      // Without condition proxy, "Oats, sugar, water" scores up to the 70 partial cap -> Verdict.safe
      final noCond = analysisService.analyze(
        ingredientsText: 'Oats, sugar, water',
        nutriments: null,
        userProfile: UserProfileModel(),
      );
      expect(noCond.healthScore, 70);
      expect(noCond.verdict, Verdict.safe);
      expect(noCond.confidenceLabel, 'Partial confidence');

      // With diabetes proxy firing and nutrition unavailable, verdict must drop to Caution at minimum
      final diabetic = analysisService.analyze(
        ingredientsText: 'Oats, sugar, water',
        nutriments: null,
        userProfile: UserProfileModel(healthConditions: ['diabetes']),
      );
      expect(diabetic.healthScore, 70);
      expect(diabetic.verdict, Verdict.caution);
      expect(diabetic.confidenceLabel, 'Partial confidence');
      expect(diabetic.personalWarnings.single.severity, WarningSeverity.avoid);
    });
  });

  group('3. ProductResultScreen UI: unavailable notice, confidence label, and proxy tag', () {
    testWidgets('shows Partial confidence, unavailable notice, CAUTION badge, and estimated from ingredients', (tester) async {
      profileService.configureForTesting(uidProvider: () => null);
      await profileService.saveProfile(
        UserProfileModel(name: 'Guest', healthConditions: ['diabetes']),
      );

      final product = await ApiService.analyzeIngredients(
        ingredients: 'Oats, sugar, water',
        productName: 'Sweet Oat Bar',
      );

      expect(product.verdict, Verdict.caution);
      expect(product.recommendation, 'Caution');

      await tester.pumpWidget(
        MaterialApp(
          home: ProductResultScreen(product: product),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Partial confidence'), findsWidgets);
      expect(
        find.text('Nutrition values not available for this scan'),
        findsWidgets,
      );
      expect(find.text('estimated from ingredients'), findsOneWidget);
      expect(find.text('Caution'), findsOneWidget);
      expect(find.text('CAUTION'), findsOneWidget);
      expect(find.text('EAT'), findsNothing);
    });

    testWidgets('shows High confidence and omits unavailable notice when nutrients are present', (tester) async {
      profileService.configureForTesting(uidProvider: () => null);
      await profileService.saveProfile(
        UserProfileModel(name: 'Guest', healthConditions: ['diabetes']),
      );

      final product = await ApiService.analyzeIngredients(
        ingredients: 'Oats, sugar, water',
        productName: 'Sweet Oat Bar',
        nutriments: {
          'sugars_100g': '20.0',
          'sodium_100g': '0.05',
          'fat_100g': '2.0',
          'saturated-fat_100g': '0.5',
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ProductResultScreen(product: product),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('High confidence'), findsWidgets);
      expect(
        find.text('Nutrition values not available for this scan'),
        findsNothing,
      );
      expect(find.text('estimated from ingredients'), findsNothing);
    });
  });
}

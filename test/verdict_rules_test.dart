import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/models/user_profile_model.dart';
import 'package:kyb_app/models/verdict.dart';
import 'package:kyb_app/screens/product/product_result_screen.dart';
import 'package:kyb_app/services/analysis_service.dart';
import 'package:kyb_app/services/api_service.dart';
import 'package:kyb_app/services/history_service.dart';
import 'package:kyb_app/services/user_profile_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  group('Verdict rules (1 -> 2 -> 3)', () {
    test('Rule 1(a): declared user allergen detected -> Avoid with clear reason', () {
      final res = analysisService.analyze(
        productName: 'Protein Bar',
        ingredientsText: 'Oats, casein, water',
        nutriments: {
          'energy-kcal_100g': 200,
          'sugars_100g': 2.0,
          'saturated-fat_100g': 0.5,
          'sodium_100g': 0.05,
          'fiber_100g': 6.0,
          'proteins_100g': 15.0,
        },
        userProfile: UserProfileModel(allergies: ['milk']),
      );

      expect(res.healthScore, greaterThanOrEqualTo(70));
      expect(res.verdict, Verdict.avoid);
      expect(
        res.verdictReasons.any(
          (r) =>
              r.toLowerCase().contains('milk') &&
              r.toLowerCase().contains('you listed a milk allergy'),
        ),
        isTrue,
      );
    });

    test('Rule 1(b): condition-specific red flags -> Avoid', () {
      final diabetic = analysisService.analyze(
        productName: 'Sweet Oats',
        ingredientsText: 'Oats, sugar, water',
        nutriments: {
          'energy-kcal_100g': 300,
          'sugars_100g': 22.0,
          'saturated-fat_100g': 0.5,
          'sodium_100g': 0.02,
          'fiber_100g': 6.0,
          'proteins_100g': 8.0,
        },
        userProfile: UserProfileModel(healthConditions: ['diabetes']),
      );
      expect(diabetic.verdict, Verdict.avoid);
      expect(
        diabetic.verdictReasons.any(
          (r) => r.contains('Sugar 22 g/100 g is high: you have diabetes'),
        ),
        isTrue,
      );

      final htn = analysisService.analyze(
        productName: 'Salty Crackers',
        ingredientsText: 'Wheat flour, salt',
        nutriments: {
          'energy-kcal_100g': 350,
          'sugars_100g': 1.0,
          'saturated-fat_100g': 0.5,
          'sodium_100g': 0.8,
          'fiber_100g': 5.0,
          'proteins_100g': 9.0,
        },
        userProfile: UserProfileModel(healthConditions: ['hypertension']),
      );
      expect(htn.verdict, Verdict.avoid);
      expect(
        htn.verdictReasons.any((r) => r.contains('you have hypertension')),
        isTrue,
      );

      final obese = analysisService.analyze(
        productName: 'Rich Butter Oats',
        ingredientsText: 'Oats, butter',
        nutriments: {
          'energy-kcal_100g': 450,
          'sugars_100g': 1.0,
          'saturated-fat_100g': 8.0,
          'sodium_100g': 0.05,
          'fat_100g': 24.0,
          'fiber_100g': 5.0,
          'proteins_100g': 8.0,
        },
        userProfile: UserProfileModel(healthConditions: ['obesity']),
      );
      expect(obese.verdict, Verdict.avoid);
      expect(
        obese.verdictReasons.any((r) => r.contains('you selected weight management')),
        isTrue,
      );
    });

    test('Rule 1(c): quality score < 40 -> Avoid even with no conditions', () {
      final res = analysisService.analyze(
        productName: 'Biscuit',
        ingredientsText: 'Wheat flour, sugar, palm oil, skimmed milk powder, butter, salt, E500, E322',
        nutriments: {
          'energy-kcal_100g': 490,
          'sugars_100g': 22.0,
          'saturated-fat_100g': 10.0,
          'sodium_100g': 0.45,
          'fat_100g': 22.0,
          'fiber_100g': 2.0,
          'proteins_100g': 6.5,
        },
        userProfile: UserProfileModel(),
      );
      expect(res.healthScore, lessThan(40));
      expect(res.verdict, Verdict.avoid);
      expect(res.verdictReasons.any((r) => r.contains('below 40')), isTrue);
    });

    test('Rule 2: Caution on 40-69 score, yellow condition flag, may-contain trace, or insufficient data', () {
      // 1) Yellow flag for diabetes at default strictness 50 -> Caution
      final yellowDiabetes = analysisService.analyze(
        productName: 'Oat Cereal',
        ingredientsText: 'Oats, sugar, water',
        nutriments: {
          'energy-kcal_100g': 320,
          'sugars_100g': 8.0,
          'saturated-fat_100g': 0.8,
          'sodium_100g': 0.02,
          'fiber_100g': 8.0,
          'proteins_100g': 10.0,
        },
        userProfile: UserProfileModel(
          healthConditions: ['diabetes'],
          strictness: 50,
        ),
      );
      expect(yellowDiabetes.healthScore, greaterThanOrEqualTo(70));
      expect(yellowDiabetes.verdict, Verdict.caution);

      // High strictness (>= 75) tightens Caution -> Avoid for relevant yellow flag
      final strictDiabetes = analysisService.analyze(
        productName: 'Oat Cereal',
        ingredientsText: 'Oats, sugar, water',
        nutriments: {
          'energy-kcal_100g': 320,
          'sugars_100g': 8.0,
          'saturated-fat_100g': 0.8,
          'sodium_100g': 0.02,
          'fiber_100g': 8.0,
          'proteins_100g': 10.0,
        },
        userProfile: UserProfileModel(
          healthConditions: ['diabetes'],
          strictness: 80,
        ),
      );
      expect(strictDiabetes.verdict, Verdict.avoid);

      // 2) Allergen only in "may contain" -> Caution
      final traceOnly = analysisService.analyze(
        productName: 'Plain Oats',
        ingredientsText: 'Oats, water. May contain traces of peanuts.',
        nutriments: {
          'energy-kcal_100g': 350,
          'sugars_100g': 1.0,
          'saturated-fat_100g': 1.0,
          'sodium_100g': 0.01,
          'fiber_100g': 10.0,
          'proteins_100g': 12.0,
        },
        userProfile: UserProfileModel(allergies: ['peanuts']),
      );
      expect(traceOnly.verdict, Verdict.caution);
      expect(
        traceOnly.verdictReasons.any((r) => r.toLowerCase().contains('may contain')),
        isTrue,
      );

      // 3) No matched ingredients ("insufficient data") -> Caution
      final noMatch = analysisService.analyze(
        productName: 'Mystery Bar',
        ingredientsText: 'Xyzgrain, abcseed',
        nutriments: {
          'energy-kcal_100g': 300,
          'sugars_100g': 1.0,
          'saturated-fat_100g': 0.5,
          'sodium_100g': 0.01,
          'fiber_100g': 8.0,
          'proteins_100g': 10.0,
        },
      );
      expect(noMatch.ingredients, isEmpty);
      expect(noMatch.verdict, Verdict.caution);
      expect(
        noMatch.verdictReasons.any((r) => r.toLowerCase().contains('insufficient data')),
        isTrue,
      );
    });

    test('Rule 3: Safe when score >= 70 and no relevant flags', () {
      final res = analysisService.analyze(
        productName: 'Rolled Oats',
        ingredientsText: 'Oats',
        nutriments: {
          'energy-kcal_100g': 370,
          'sugars_100g': 1.0,
          'saturated-fat_100g': 1.2,
          'sodium_100g': 0.01,
          'fiber_100g': 10.0,
          'proteins_100g': 13.0,
        },
        userProfile: UserProfileModel(
          healthConditions: ['diabetes'],
          allergies: ['milk'],
        ),
      );
      expect(res.healthScore, greaterThanOrEqualTo(70));
      expect(res.verdict, Verdict.safe);
    });
  });

  group('General vs Personal UI & HistoryService migration', () {
    testWidgets('guest with no conditions/allergies sees General verdict, Product Quality, no Personal verdict, and setup note', (tester) async {
      profileService.configureForTesting(uidProvider: () => null);

      final product = await ApiService.analyzeIngredients(
        ingredients: 'Oats, water',
        productName: 'Rolled Oats',
        nutriments: {
          'energy-kcal_100g': 370,
          'sugars_100g': 1.0,
          'saturated-fat_100g': 1.2,
          'sodium_100g': 0.01,
          'fiber_100g': 10.0,
          'proteins_100g': 13.0,
        },
      );

      await tester.pumpWidget(
        MaterialApp(home: ProductResultScreen(product: product)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Product Quality'), findsOneWidget);
      expect(find.text('General'), findsOneWidget);
      expect(find.text('Safe'), findsOneWidget);
      expect(find.text('Personal Verdict'), findsNothing);
      expect(
        find.text('Add conditions or allergies for a personal verdict'),
        findsOneWidget,
      );
      expect(
        find.text('Set up your profile for a personal verdict'),
        findsOneWidget,
      );
      expect(find.text('EAT'), findsNothing);
      expect(find.text('MODERATE'), findsNothing);
    });

    test('HistoryService gracefully migrates legacy EAT / MODERATE / AVOID entries', () async {
      final legacyEntries = [
        jsonEncode({
          'id': 'old-1',
          'name': 'Old Safe Item',
          'brand': 'Brand A',
          'ingredients': 'Oats',
          'rating': 5,
          'pros': [],
          'cons': [],
          'allergens': [],
          'isVeg': true,
          'healthSummary': 'Old summary',
          'recommendation': 'EAT',
          'personalAdvice': '',
          'scannedAt': '2026-01-01T10:00:00.000Z',
        }),
        jsonEncode({
          'id': 'old-2',
          'name': 'Old Moderate Item',
          'brand': 'Brand B',
          'ingredients': 'Wheat flour',
          'rating': 3,
          'pros': [],
          'cons': [],
          'allergens': [],
          'isVeg': true,
          'healthSummary': 'Old summary',
          'recommendation': 'MODERATE',
          'personalAdvice': '',
          'scannedAt': '2026-01-02T10:00:00.000Z',
        }),
        jsonEncode({
          'id': 'old-3',
          'name': 'Old Avoid Item',
          'brand': 'Brand C',
          'ingredients': 'Sugar',
          'rating': 1,
          'pros': [],
          'cons': [],
          'allergens': [],
          'isVeg': true,
          'healthSummary': 'Old summary',
          'recommendation': 'AVOID',
          'personalAdvice': '',
          'scannedAt': '2026-01-03T10:00:00.000Z',
        }),
      ];

      SharedPreferences.setMockInitialValues({'scan_history': legacyEntries});

      final migrated = await HistoryService.getHistory();
      expect(migrated, hasLength(3));
      // Sorted newest first
      expect(migrated[0].id, 'old-3');
      expect(migrated[0].verdict, Verdict.avoid);
      expect(migrated[0].recommendation, 'Avoid');

      expect(migrated[1].id, 'old-2');
      expect(migrated[1].verdict, Verdict.caution);
      expect(migrated[1].recommendation, 'Caution');

      expect(migrated[2].id, 'old-1');
      expect(migrated[2].verdict, Verdict.safe);
      expect(migrated[2].recommendation, 'Safe');

      // Persisted without legacy labels
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList('scan_history')!;
      for (final raw in stored) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        expect(map['verdict'], isIn(['safe', 'caution', 'avoid']));
        expect(map['recommendation'], isIn(['Safe', 'Caution', 'Avoid']));
      }
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/engine/scorer.dart';
import 'package:kyb_app/models/product_model.dart';
import 'package:kyb_app/models/verdict.dart';
import 'package:kyb_app/screens/product/product_result_screen.dart';
import 'package:kyb_app/services/analysis_service.dart';
import 'package:kyb_app/services/user_profile_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final analysisService = AnalysisService();

  setUpAll(() async {
    await IngredientDB().init();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserProfileService().resetForTesting();
  });

  final pilotProducts = <({
    String name,
    String ingredients,
    Map<String, dynamic> nutriments,
    int minTarget,
    int maxTarget,
  })>[
    (
      name: 'Plain Atta',
      ingredients: 'Whole wheat flour',
      nutriments: {
        'energy-kcal_100g': 340,
        'sugars_100g': 0.4,
        'saturated-fat_100g': 0.3,
        'sodium_100g': 0.01,
        'fat_100g': 1.7,
        'fiber_100g': 11.0,
        'proteins_100g': 12.0,
      },
      minTarget: 80,
      maxTarget: 100,
    ),
    (
      name: 'Rolled Oats',
      ingredients: 'Oats',
      nutriments: {
        'energy-kcal_100g': 370,
        'sugars_100g': 1.0,
        'saturated-fat_100g': 1.2,
        'sodium_100g': 0.01,
        'fat_100g': 6.9,
        'fiber_100g': 10.0,
        'proteins_100g': 13.0,
      },
      minTarget: 80,
      maxTarget: 100,
    ),
    (
      name: 'Plain Curd',
      ingredients: 'Milk, active cultures',
      nutriments: {
        'energy-kcal_100g': 60,
        'sugars_100g': 4.0,
        'saturated-fat_100g': 2.0,
        'sodium_100g': 0.05,
        'fat_100g': 3.5,
        'fiber_100g': 0.0,
        'proteins_100g': 3.5,
      },
      minTarget: 80,
      maxTarget: 100,
    ),
    (
      name: 'Ketchup',
      ingredients: 'Tomatoes, sugar, vinegar, salt, spices',
      nutriments: {
        'energy-kcal_100g': 110,
        'sugars_100g': 22.0,
        'saturated-fat_100g': 0.0,
        'sodium_100g': 0.9,
        'fat_100g': 0.1,
        'fiber_100g': 0.5,
        'proteins_100g': 1.2,
      },
      minTarget: 45,
      maxTarget: 60,
    ),
    (
      name: 'Diet Cola',
      ingredients:
          'Carbonated water, E150, phosphoric acid, aspartame, acesulfame potassium, caffeine, citric acid',
      nutriments: {
        'energy-kcal_100g': 0,
        'sugars_100g': 0.0,
        'saturated-fat_100g': 0.0,
        'sodium_100g': 0.02,
        'fat_100g': 0.0,
        'fiber_100g': 0.0,
        'proteins_100g': 0.0,
      },
      minTarget: 45,
      maxTarget: 60,
    ),
    (
      name: 'Chocolate Spread',
      ingredients:
          'Sugar, palm oil, hazelnuts, skimmed milk powder, cocoa, E322, vanillin flavour',
      nutriments: {
        'energy-kcal_100g': 540,
        'sugars_100g': 56.0,
        'saturated-fat_100g': 11.0,
        'sodium_100g': 0.04,
        'fat_100g': 31.0,
        'fiber_100g': 3.4,
        'proteins_100g': 6.0,
      },
      minTarget: 25,
      maxTarget: 40,
    ),
    (
      name: 'Biscuit',
      ingredients:
          'Wheat flour, sugar, palm oil, skimmed milk powder, butter, salt, E500, E322',
      nutriments: {
        'energy-kcal_100g': 490,
        'sugars_100g': 22.0,
        'saturated-fat_100g': 10.0,
        'sodium_100g': 0.45,
        'fat_100g': 22.0,
        'fiber_100g': 2.0,
        'proteins_100g': 6.5,
      },
      minTarget: 25,
      maxTarget: 40,
    ),
    (
      name: 'Namkeen',
      ingredients: 'Chickpea flour, palm oil, salt, spices, monosodium glutamate',
      nutriments: {
        'energy-kcal_100g': 525,
        'sugars_100g': 2.0,
        'saturated-fat_100g': 9.0,
        'sodium_100g': 0.85,
        'fat_100g': 30.0,
        'fiber_100g': 4.0,
        'proteins_100g': 11.0,
      },
      minTarget: 25,
      maxTarget: 40,
    ),
    (
      name: 'Cola',
      ingredients:
          'Carbonated water, sugar, E150, phosphoric acid, caffeine, natural flavour',
      nutriments: {
        'energy-kcal_100g': 43,
        'sugars_100g': 10.6,
        'saturated-fat_100g': 0.0,
        'sodium_100g': 0.01,
        'fat_100g': 0.0,
        'fiber_100g': 0.0,
        'proteins_100g': 0.0,
      },
      minTarget: 15,
      maxTarget: 30,
    ),
    (
      name: 'Instant Noodles',
      ingredients: 'Wheat flour, palm oil, salt, sugar, E621, E451, E500',
      nutriments: {
        'energy-kcal_100g': 455,
        'sugars_100g': 2.5,
        'saturated-fat_100g': 8.5,
        'sodium_100g': 1.1,
        'fat_100g': 19.0,
        'fiber_100g': 2.5,
        'proteins_100g': 8.5,
      },
      minTarget: 20,
      maxTarget: 35,
    ),
  ];

  test('10 pilot products: non-linear grade curve hits all target bands', () {
    // ignore: avoid_print
    print('\n=== 10 PILOT PRODUCT SCORES (GRADE-BASED NON-LINEAR) ===');
    for (final p in pilotProducts) {
      final res = analysisService.analyze(
        productName: p.name,
        ingredientsText: p.ingredients,
        nutriments: p.nutriments,
      );
      final b = res.breakdown!;
      // ignore: avoid_print
      print(
        '${p.name.padRight(18)} -> score=${res.healthScore.toString().padLeft(3)} '
        '(target ${p.minTarget}-${p.maxTarget}) '
        '| nutri=${res.nutriScore} '
        '| conf=${res.confidence.name.padRight(7)} '
        '| breakdown={nutrition:${b.nutrition}, additives:${b.additives}, processing:${b.processing}} '
        '| verdict="${res.verdict}"',
      );
      expect(
        res.healthScore,
        inInclusiveRange(p.minTarget, p.maxTarget),
        reason:
            '${p.name} scored ${res.healthScore}, expected ${p.minTarget}-${p.maxTarget}',
      );
    }
  });

  test('Partial-data cases (nutriments=null): Biscuit, Namkeen, Instant Noodles, Ketchup', () {
    const names = {'Biscuit', 'Namkeen', 'Instant Noodles', 'Ketchup'};
    // ignore: avoid_print
    print('\n=== PARTIAL-DATA COMPARISON (OCR / nutriments = null) ===');

    for (final p in pilotProducts.where((e) => names.contains(e.name))) {
      final full = analysisService.analyze(
        productName: p.name,
        ingredientsText: p.ingredients,
        nutriments: p.nutriments,
      );
      final partial = analysisService.analyze(
        productName: p.name,
        ingredientsText: p.ingredients,
        nutriments: null,
      );

      final delta = (partial.healthScore - full.healthScore).abs();
      final pb = partial.breakdown!;
      final fb = full.breakdown!;

      // ignore: avoid_print
      print(
        '${p.name.padRight(16)} -> full=${full.healthScore} (N:${fb.nutrition}, A:${fb.additives}, P:${fb.processing}) '
        '| partial=${partial.healthScore} (N:${pb.nutrition}, A:${pb.additives}, P:${pb.processing}) '
        '| conf=${partial.confidence.name} | delta=$delta'
        '${delta > 25 ? " [EXCEEDS 25: missing Nutrition (was ${fb.nutrition}/60) inflated redistributed score]" : ""}',
      );

      expect(partial.healthScore, lessThanOrEqualTo(70));
      expect(partial.confidence, ScoreConfidence.partial);
      expect(pb.nutrition, isNull);
    }
  });

  test('Buldak ramen cup: OFF-style data + INS 621/627/631 + maltodextrin + palm oil', () {
    final buldak = analysisService.analyze(
      productName: 'Buldak Ramen Cup',
      ingredientsText:
          'Wheat flour, palm oil, maltodextrin, salt, sugar, INS 621, INS 627, INS 631',
      nutriments: {
        'energy-kcal_100g': 430,
        'sugars_100g': 4.5,
        'sodium_100g': 1.2,
        'fat_100g': 14.0,
        'saturated-fat_100g': 6.5,
        'fiber_100g': 2.0,
        'proteins_100g': 8.0,
      },
    );
    final b = buldak.breakdown!;
    // ignore: avoid_print
    print(
      '\n=== BULDAK RAMEN CUP ===\n'
      'Buldak Ramen Cup   -> score=${buldak.healthScore} | nutri=${buldak.nutriScore} '
      '| conf=${buldak.confidence.name} '
      '| breakdown={nutrition:${b.nutrition}, additives:${b.additives}, processing:${b.processing}} '
      '| verdict="${buldak.verdict}"',
    );
    expect(buldak.confidence, ScoreConfidence.high);
    expect(buldak.healthScore, lessThan(40));
  });

  test('unmatched plain tokens incur 0 penalty; unmatched additive-like tokens incur -3 each', () {
    final plainUnmatched = analysisService.analyze(
      productName: 'Herbal Mix',
      ingredientsText: 'Oats, xyzgrain, fooherb, barspice',
      nutriments: null,
    );
    expect(plainUnmatched.breakdown!.additives, 25);
    expect(plainUnmatched.confidence, ScoreConfidence.low);

    final additiveUnmatched = analysisService.analyze(
      productName: 'Unknown Mix',
      ingredientsText: 'Oats, E888, INS 887, berry flavouring, synthetic colour',
      nutriments: null,
    );
    expect(
      additiveUnmatched.unknownIngredients,
      containsAll(['e888', 'ins 887', 'berry flavouring', 'synthetic colour']),
    );
    expect(additiveUnmatched.breakdown!.additives, 25 - 4 * 3);
  });

  test('removes no-matches=50 override and returns partial/low score instead', () {
    final noMatchesWithNutrition = analysisService.analyze(
      productName: 'Mystery Bar',
      ingredientsText: 'Xyzgrain, abcseed',
      nutriments: {
        'energy-kcal_100g': 350,
        'sugars_100g': 1.0,
        'saturated-fat_100g': 0.5,
        'sodium_100g': 0.01,
        'fiber_100g': 8.0,
        'proteins_100g': 10.0,
      },
    );
    expect(noMatchesWithNutrition.ingredients, isEmpty);
    expect(noMatchesWithNutrition.healthScore, isNot(50));
    expect(noMatchesWithNutrition.healthScore, greaterThan(80));
    expect(noMatchesWithNutrition.confidence, ScoreConfidence.partial);

    final noMatchesNoNutrition = analysisService.analyze(
      productName: 'Mystery Mix',
      ingredientsText: 'Xyzgrain, abcseed',
      nutriments: null,
    );
    expect(noMatchesNoNutrition.ingredients, isEmpty);
    expect(noMatchesNoNutrition.healthScore, isNot(50));
    expect(noMatchesNoNutrition.healthScore, 70);
    expect(noMatchesNoNutrition.confidence, ScoreConfidence.low);
    expect(noMatchesNoNutrition.breakdown!.nutrition, isNull);
  });

  testWidgets('ProductResultScreen displays score breakdown {nutrition, additives, processing}', (tester) async {
    UserProfileService().configureForTesting(uidProvider: () => null);

    final analysis = analysisService.analyze(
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
    );

    final product = ProductModel(
      id: 'oats-1',
      name: 'Rolled Oats',
      brand: 'Test',
      ingredients: 'Oats',
      rating: 5,
      pros: analysis.pros,
      cons: analysis.cons,
      allergens: const [],
      isVeg: true,
      healthSummary: '',
      recommendation: 'Safe',
      verdict: Verdict.safe,
      personalAdvice: '',
      analysis: analysis,
    );

    await tester.pumpWidget(
      MaterialApp(home: ProductResultScreen(product: product)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nutrition: ${analysis.breakdown!.nutrition}/60'), findsOneWidget);
    expect(find.text('Additives: ${analysis.breakdown!.additives}/25'), findsOneWidget);
    expect(find.text('Processing: ${analysis.breakdown!.processing}/15'), findsOneWidget);
  });
}

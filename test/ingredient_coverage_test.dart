import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/models/ingredient_model.dart';
import 'package:kyb_app/models/product_model.dart';
import 'package:kyb_app/models/user_profile_model.dart';
import 'package:kyb_app/models/verdict.dart';
import 'package:kyb_app/screens/product/product_result_screen.dart';
import 'package:kyb_app/services/analysis_service.dart';
import 'package:kyb_app/services/api_service.dart';
import 'package:kyb_app/services/openfoodfacts_service.dart';
import 'package:kyb_app/services/user_profile_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final db = IngredientDB();
  final analysisService = AnalysisService();

  setUpAll(() async {
    await db.init();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserProfileService().resetForTesting();
    UserProfileService().configureForTesting(uidProvider: () => null);
  });

  group('1 & 2. Offline extended DB + neutral food ingredients', () {
    test('loads merged extended DB (>5000 entries) with metadata & Indian synonyms', () {
      expect(db.isLoaded, isTrue);
      expect(db.entryCount, greaterThan(5000));

      // Curated entry keeps its curated risk & effects, enriched with OFF fields
      final curcumin = db.getByCode('E100');
      expect(curcumin, isNotNull);
      expect(curcumin!.id, 'curcumin');
      expect(curcumin.risk, RiskLevel.avoid);
      expect(curcumin.effects, isNotEmpty);
      expect(curcumin.eNumber, '100');
      expect(curcumin.source, contains('Open Food Facts'));

      // Plain Indian/global staples are marked "neutral food ingredient"
      for (final staple in [
        'rice',
        'chawal',
        'wheat flour',
        'maida',
        'atta',
        'milk',
        'doodh',
        'sugar',
        'cheeni',
        'salt',
        'namak',
        'palm oil',
        'palmolein',
        'suji',
        'besan',
        'curd',
        'dahi',
      ]) {
        final ing = db.getByAlias(staple) ?? db.getByName(staple);
        expect(ing, isNotNull, reason: 'Expected staple "$staple" to match');
        expect(
          ing!.type,
          'neutral food ingredient',
          reason: 'Expected "$staple" (${ing.id}) to be neutral food ingredient',
        );
      }

      // Allergen group & vegan/vegetarian metadata from OFF taxonomies
      final milk = db.getByName('milk');
      expect(milk!.allergenGroup, 'milk');
      expect(milk.vegetarian, 'yes');
      expect(milk.vegan, 'no');
    });

    test('plain neutral food ingredients count as matched with 0 additive penalty', () {
      final res = analysisService.analyze(
        productName: 'Simple Khichdi Mix',
        ingredientsText: 'Rice, moong dal, salt, turmeric, cumin, ghee',
        nutriments: {
          'energy-kcal_100g': 340,
          'sugars_100g': 1.0,
          'saturated-fat_100g': 2.0,
          'sodium_100g': 0.25,
          'fiber_100g': 5.0,
          'proteins_100g': 11.0,
        },
      );

      expect(res.ingredients.length, greaterThanOrEqualTo(5));
      expect(res.breakdown!.additives, 25);
      expect(res.breakdown!.processing, 15);
      expect(res.novaScore, 1);

      // Rice, sugar, palm oil, salt carry 0 additive penalty even with caution risk on sugar/palm oil
      final staples = analysisService.analyze(
        productName: 'Staple Mix',
        ingredientsText: 'Rice, wheat flour, milk, sugar, salt, palm oil',
        nutriments: {
          'energy-kcal_100g': 400,
          'sugars_100g': 15.0,
          'saturated-fat_100g': 6.0,
          'sodium_100g': 0.4,
          'fiber_100g': 2.0,
          'proteins_100g': 6.0,
        },
      );
      expect(staples.unknownIngredients, isEmpty);
      expect(staples.ingredients.length, 6);
      expect(staples.breakdown!.additives, 25);
    });
  });

  group('3 & 4. OFF cross-check, unknown-token fallback, cache & 8s cap', () {
    test('OFFProduct parses cross-check tags, caches locally, and never overrides score', () async {
      int httpCalls = 0;
      final mockClient = MockClient((request) async {
        httpCalls++;
        if (request.url.path.contains('/api/v0/product/')) {
          return http.Response(
            jsonEncode({
              'status': 1,
              'product': {
                'product_name': 'Test Biscuit',
                'brands': 'TestCo',
                'ingredients_text': 'Wheat flour, sugar, e888, xyz mystery palm',
                'nutriments': {
                  'energy-kcal_100g': 460,
                  'sugars_100g': 24.0,
                  'saturated-fat_100g': 9.0,
                  'sodium_100g': 0.4,
                  'fiber_100g': 2.0,
                  'proteins_100g': 6.0,
                },
                'additives_tags': ['en:e888'],
                'allergens_tags': ['en:gluten', 'en:milk'],
                'ingredients_analysis_tags': ['en:palm-oil', 'en:vegetarian'],
                'nova_group': 4,
                'nutriscore_grade': 'e',
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'products': []}), 200);
      });

      final offService = OpenFoodFactsService(client: mockClient);
      ApiService.setOffServiceForTesting(offService);

      final p1 = await ApiService.scanBarcode(barcode: '1234567890');
      expect(httpCalls, greaterThanOrEqualTo(1));
      expect(p1.analysis?.offData, isNotNull);
      expect(p1.analysis!.offData!.novaGroup, 4);
      expect(p1.analysis!.offData!.nutriScoreGrade, 'E');
      expect(p1.analysis!.offData!.noteForToken('e888'), isNotNull);

      // Compare rule-based result WITHOUT offProduct vs WITH offProduct:
      // score, verdict, novaScore, and nutriScore must match identically.
      final ruleOnly = analysisService.analyze(
        productName: 'Test Biscuit',
        ingredientsText: 'Wheat flour, sugar, e888, xyz mystery palm',
        nutriments: p1.analysis!.nutriments,
        userProfile: UserProfileModel(),
      );
      expect(p1.healthScore, ruleOnly.healthScore);
      expect(p1.verdict, ruleOnly.verdict);
      expect(p1.analysis!.novaScore, ruleOnly.novaScore);
      expect(p1.analysis!.nutriScore, ruleOnly.nutriScore);

      // Second barcode fetch must hit SharedPreferences cache with 0 new barcode HTTP calls
      final callsBeforeCacheRead = httpCalls;
      final cachedProduct = await offService.fetchByBarcode('1234567890');
      expect(httpCalls, callsBeforeCacheRead);
      expect(cachedProduct.novaGroup, 4);
    });

    test('unknown token lookup caches in SharedPreferences and handles network errors/timeouts', () async {
      int tokenCalls = 0;
      final client = MockClient((request) async {
        tokenCalls++;
        if (request.url.toString().contains('slowtoken')) {
          await Future.delayed(const Duration(milliseconds: 300));
          throw TimeoutException('Simulated timeout');
        }
        return http.Response(
          jsonEncode({
            'products': [
              {
                'additives_tags': ['en:e999'],
                'allergens_tags': [],
                'ingredients_analysis_tags': [],
                'ingredients_tags': ['en:exotic-gum'],
                'nova_group': 4,
                'nutriscore_grade': 'c',
              }
            ]
          }),
          200,
        );
      });

      final offService = OpenFoodFactsService(client: client);
      final first = await offService.lookupUnknownToken(
        'exotic gum',
        timeout: const Duration(seconds: 8),
      );
      expect(first, isNotNull);
      expect(first!.found, isTrue);
      expect(first.ingredientsTags, contains('en:exotic-gum'));
      expect(tokenCalls, 1);

      // Cached hit: 0 additional network calls
      final second = await offService.lookupUnknownToken('exotic gum');
      expect(second, isNotNull);
      expect(second!.found, isTrue);
      expect(tokenCalls, 1);

      // Error/timeout path never throws and stays well under timeout
      final errResult = await offService.lookupUnknownToken(
        'slowtoken',
        timeout: const Duration(milliseconds: 50),
      );
      expect(errResult, isNull);
    });
  });

  group('5. UI shows "Ingredients analysed: X of Y", unknown list, and "OFF data"', () {
    testWidgets('ProductResultScreen renders analysed ratio, unknown items, and OFF data card', (tester) async {
      final analysis = analysisService.analyze(
        productName: 'Mystery Treat',
        ingredientsText: 'Wheat flour, sugar, e888',
        nutriments: {
          'energy-kcal_100g': 420,
          'sugars_100g': 18.0,
          'saturated-fat_100g': 5.0,
          'sodium_100g': 0.3,
          'fiber_100g': 2.0,
          'proteins_100g': 6.0,
        },
        offProduct: const OFFProduct(
          name: 'Mystery Treat',
          brand: 'BrandX',
          ingredientsText: 'Wheat flour, sugar, e888',
          nutriments: {},
          additivesTags: ['en:e888'],
          allergensTags: ['en:gluten'],
          ingredientsAnalysisTags: ['en:vegetarian'],
          novaGroup: 4,
          nutriscoreGrade: 'D',
        ),
      );

      final product = ProductModel(
        id: 'mystery-1',
        name: 'Mystery Treat',
        brand: 'BrandX',
        ingredients: 'Wheat flour, sugar, e888',
        rating: 3,
        pros: analysis.pros,
        cons: analysis.cons,
        allergens: analysis.allergens,
        isVeg: true,
        healthSummary: '',
        recommendation: analysis.verdict.label,
        verdict: analysis.verdict,
        verdictReasons: analysis.verdictReasons,
        personalAdvice: '',
        analysis: analysis,
      );

      await tester.pumpWidget(
        MaterialApp(home: ProductResultScreen(product: product)),
      );
      await tester.pumpAndSettle();

      final total = analysis.ingredients.length + analysis.unknownIngredients.length;
      expect(
        find.text('Ingredients analysed: ${analysis.ingredients.length} of $total'),
        findsAtLeastNWidgets(1),
      );
      expect(find.textContaining('e888'), findsAtLeastNWidgets(1));
      expect(find.text('OFF data'), findsAtLeastNWidgets(1));
      expect(find.textContaining('Open Food Facts (ODbL)'), findsOneWidget);
    });
  });
}

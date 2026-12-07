import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/models/product_model.dart';
import 'package:kyb_app/models/search_result_model.dart';
import 'package:kyb_app/models/verdict.dart';
import 'package:kyb_app/screens/product/product_result_screen.dart';
import 'package:kyb_app/screens/search/search_screen.dart';
import 'package:kyb_app/services/analysis_service.dart';
import 'package:kyb_app/services/api_service.dart';
import 'package:kyb_app/services/openfoodfacts_service.dart';
import 'package:kyb_app/services/user_profile_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await IngredientDB().init();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserProfileService().resetForTesting();
    UserProfileService().configureForTesting(uidProvider: () => null);
  });

  group('1-3. OFF search parameters, two-pass India->Global, and client filtering', () {
    test('requests exact OFF parameters, skips global pass when >=6 India usable, and filters unusable rows', () async {
      final requestedUris = <Uri>[];
      final client = MockClient((req) async {
        requestedUris.add(req.url);
        return http.Response(
          jsonEncode({
            'products': [
              // Valid English via product_name_en
              for (int i = 0; i < 6; i++)
                {
                  'code': '100$i',
                  'product_name': 'Ignored',
                  'product_name_en': 'Maggi Noodles $i',
                  'brands': 'Nestle',
                  'image_front_small_url': '',
                  'ingredients_text_en': 'Wheat flour, palm oil, salt',
                  'lang': 'hi',
                  'countries_tags': ['en:india'],
                  'allergens_tags': ['en:gluten'],
                },
              // Drop: 1-char name "3"
              {
                'code': '2001',
                'product_name_en': '3',
                'ingredients_text_en': 'Sugar, water',
                'lang': 'en',
              },
              // Drop: non-English without product_name_en
              {
                'code': '2002',
                'product_name': 'Nouilles instantanées',
                'ingredients_text_en': 'Wheat flour',
                'lang': 'fr',
              },
              // Drop: empty ingredients_text_en
              {
                'code': '2003',
                'product_name_en': 'Empty Ingredients Snack',
                'ingredients_text_en': '   ',
                'lang': 'en',
              },
            ]
          }),
          200,
        );
      });

      final off = OpenFoodFactsService(client: client);
      final results = await off.searchProducts('maggi');

      expect(requestedUris.length, 1); // >= 6 India results -> no Pass 2
      final q = requestedUris.first.queryParameters;
      expect(q['search_terms'], 'maggi');
      expect(q['page_size'], '40');
      expect(q['sort_by'], 'unique_scans_n');
      expect(q['countries_tags_en'], 'india');
      expect(
        q['fields'],
        'code,product_name,product_name_en,brands,image_front_small_url,ingredients_text_en,lang,countries_tags,allergens_tags',
      );
      expect(results.length, 6);
      expect(results.every((r) => r.productName.startsWith('Maggi Noodles')), isTrue);
    });

    test('falls back to global pass when India yields < 6 usable results and deduplicates', () async {
      final requestedUris = <Uri>[];
      final client = MockClient((req) async {
        requestedUris.add(req.url);
        final isIndia = req.url.queryParameters['countries_tags_en'] == 'india';
        return http.Response(
          jsonEncode({
            'products': isIndia
                ? [
                    {
                      'code': 'IN1',
                      'product_name': 'Snickers India',
                      'lang': 'en',
                      'ingredients_text_en': 'Sugar, peanuts, milk',
                    }
                  ]
                : [
                    {
                      'code': 'IN1', // duplicate code
                      'product_name_en': 'Snickers India',
                      'lang': 'en',
                      'ingredients_text_en': 'Sugar, peanuts, milk',
                    },
                    {
                      'code': 'GL1',
                      'product_name_en': 'Snickers Global',
                      'lang': 'en',
                      'ingredients_text_en': 'Sugar, peanuts, cocoa butter',
                    },
                  ],
          }),
          200,
        );
      });

      final off = OpenFoodFactsService(client: client);
      final results = await off.searchProducts('snickers');

      expect(requestedUris.length, 2);
      expect(requestedUris[0].queryParameters['countries_tags_en'], 'india');
      expect(requestedUris[1].queryParameters.containsKey('countries_tags_en'), isFalse);
      expect(results.map((r) => r.code).toList(), ['IN1', 'GL1']);
    });
  });

  group('3 & 5. SearchScreen 15-item cap + Show more + friendly error message', () {
    testWidgets('shows at most 15 results initially with Show more button for the rest', (tester) async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'products': [
                for (int i = 0; i < 20; i++)
                  {
                    'code': 'CODE$i',
                    'product_name_en': 'Amul Product $i',
                    'brands': 'Amul',
                    'ingredients_text_en': 'Milk, sugar',
                    'lang': 'en',
                  }
              ]
            }),
            200,
          ));
      ApiService.setOffServiceForTesting(OpenFoodFactsService(client: client));

      await tester.pumpWidget(const MaterialApp(home: SearchScreen()));
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'amul');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      // Initially 15 items rendered (index 0..14); item 15 is hidden behind Show more
      expect(find.text('Amul Product 0'), findsOneWidget);
      expect(find.text('Amul Product 15'), findsNothing);

      final listScrollable = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.text('Show more (5 remaining)'),
        300,
        scrollable: listScrollable,
      );
      expect(find.text('Show more (5 remaining)'), findsOneWidget);
      await tester.tap(find.text('Show more (5 remaining)'));
      await tester.pumpAndSettle();

      expect(find.text('Show more (5 remaining)'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Amul Product 19'),
        300,
        scrollable: listScrollable,
      );
      expect(find.text('Amul Product 19'), findsOneWidget);
    });

    testWidgets('shows friendly error message on timeout/network failure', (tester) async {
      final client = MockClient((_) async => throw TimeoutException('timeout'));
      ApiService.setOffServiceForTesting(OpenFoodFactsService(client: client));

      await tester.pumpWidget(const MaterialApp(home: SearchScreen()));
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'amul');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(find.text('Search unavailable'), findsOneWidget);
      expect(find.textContaining('8 seconds'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('does NOT auto-search while typing; searches only on Enter or search button', (tester) async {
      int calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response(
          jsonEncode({
            'products': [
              {
                'code': 'M1',
                'product_name_en': 'Maggi Noodles',
                'ingredients_text_en': 'Wheat flour, palm oil, salt',
                'lang': 'en',
              }
            ]
          }),
          200,
        );
      });
      ApiService.setOffServiceForTesting(OpenFoodFactsService(client: client));

      await tester.pumpWidget(const MaterialApp(home: SearchScreen()));
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'maggi');
      await tester.pump(const Duration(seconds: 2));
      expect(calls, 0);

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(calls, greaterThanOrEqualTo(1));
      expect(find.text('Maggi Noodles'), findsOneWidget);
    });

    test('retries once on transient HTTP 503 and throws friendly 503 message if persistent', () async {
      int attempts = 0;
      final retrySuccessClient = MockClient((_) async {
        attempts++;
        if (attempts == 1) return http.Response('Service Unavailable', 503);
        return http.Response(
          jsonEncode({
            'products': [
              for (int i = 0; i < 6; i++)
                {
                  'code': 'R$i',
                  'product_name_en': 'Parle-G $i',
                  'ingredients_text_en': 'Wheat flour, sugar',
                  'lang': 'en',
                }
            ]
          }),
          200,
        );
      });

      final offOk = OpenFoodFactsService(client: retrySuccessClient);
      final res = await offOk.searchProducts('parle g');
      expect(attempts, 2);
      expect(res.length, 6);

      final persistent503Client =
          MockClient((_) async => http.Response('Service Unavailable', 503));
      final offFail = OpenFoodFactsService(client: persistent503Client);
      expect(
        () => offFail.searchProducts('parle g'),
        throwsA(
          predicate((e) => e.toString().contains('503')),
        ),
      );
    });
  });

  group('4. Non-English ingredients & Insufficient data handling', () {
    test('fetchByBarcode prefers ingredients_text_en over non-English ingredients_text', () async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 1,
              'product': {
                'product_name': 'Chocolat',
                'product_name_en': 'Dark Chocolate',
                'lang': 'fr',
                'ingredients_text': 'Sucre, pâte de cacao',
                'ingredients_text_en': 'Sugar, cocoa mass, cocoa butter',
              },
            }),
            200,
          ));
      final off = OpenFoodFactsService(client: client);
      final parsed = await off.fetchByBarcode('3017620422003');
      expect(parsed.ingredientsText, 'Sugar, cocoa mass, cocoa butter');
      expect(parsed.ingredientsNotInEnglish, isFalse);
    });

    testWidgets('non-English barcode product shows banner, Insufficient data, NO verdict, and fallback buttons', (tester) async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 1,
              'product': {
                'product_name': 'Biscuit Français',
                'lang': 'fr',
                'ingredients_text': 'Farine de blé, sucre, beurre',
                'nutriments': {'sugars_100g': 20.0},
              },
            }),
            200,
          ));
      ApiService.setOffServiceForTesting(OpenFoodFactsService(client: client));

      final product = await ApiService.scanBarcode(barcode: '333444555');
      expect(product.analysis!.ingredientsNotInEnglish, isTrue);

      await tester.pumpWidget(
        MaterialApp(home: ProductResultScreen(product: product)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ingredients are not available in English'), findsOneWidget);
      expect(find.text('Insufficient data'), findsOneWidget);
      expect(find.text('Scan label (OCR)'), findsAtLeastNWidgets(1));
      expect(find.text('Type ingredients'), findsAtLeastNWidgets(1));
      // Verdict must NOT be shown
      expect(find.text('Safe'), findsNothing);
      expect(find.text('Caution'), findsNothing);
      expect(find.text('Avoid'), findsNothing);
    });

    testWidgets('fewer than 30% matched tokens hides verdict and shows Insufficient data + fallback buttons', (tester) async {
      final analysis = AnalysisService().analyze(
        productName: 'Sparse Product',
        ingredientsText: 'Sugar, xyzfoo, abcbar, qwezap, mnonon',
        nutriments: {'sugars_100g': 12.0},
      );
      // 1 of 5 = 20% < 30%
      expect(analysis.ingredients.length, 1);
      expect(analysis.unknownIngredients.length, 4);

      final product = ProductModel(
        id: 'sparse-1',
        name: 'Sparse Product',
        brand: 'Test',
        ingredients: 'Sugar, xyzfoo, abcbar, qwezap, mnonon',
        rating: 3,
        pros: analysis.pros,
        cons: analysis.cons,
        allergens: const [],
        isVeg: true,
        healthSummary: '',
        recommendation: analysis.verdict.label,
        verdict: analysis.verdict,
        personalAdvice: '',
        analysis: analysis,
      );

      await tester.pumpWidget(
        MaterialApp(home: ProductResultScreen(product: product)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Insufficient data'), findsOneWidget);
      expect(find.text('Scan label (OCR)'), findsOneWidget);
      expect(find.text('Type ingredients'), findsOneWidget);
      expect(find.text('Safe'), findsNothing);
      expect(find.text('Caution'), findsNothing);
      expect(find.text('Avoid'), findsNothing);
    });
  });
}

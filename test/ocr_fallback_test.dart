import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/models/ocr_fallback_context.dart';
import 'package:kyb_app/models/product_model.dart';
import 'package:kyb_app/models/user_profile_model.dart';
import 'package:kyb_app/models/verdict.dart';
import 'package:kyb_app/screens/product/product_result_screen.dart';
import 'package:kyb_app/screens/scan/ocr_scanner_screen.dart';
import 'package:kyb_app/screens/scan/scan_screen.dart';
import 'package:kyb_app/services/api_service.dart';
import 'package:kyb_app/services/openfoodfacts_service.dart';
import 'package:kyb_app/services/user_profile_service.dart';
import 'package:kyb_app/widgets/scan/missing_ingredients_sheet.dart';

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

  group('Barcode-to-OCR fallback triggers & OFF nutriment merge', () {
    test('throws ProductNotFoundException when barcode is absent (status 0)', () async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({'status': 0}),
            200,
          ));
      ApiService.setOffServiceForTesting(OpenFoodFactsService(client: client));

      expect(
        () => ApiService.scanBarcode(barcode: '0000000000000'),
        throwsA(isA<ProductNotFoundException>()),
      );
    });

    test('throws MissingIngredientsException when product has empty or <10-char ingredientsText and keeps nutriments', () async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 1,
              'product': {
                'product_name': 'High-Sugar Cookie',
                'brands': 'BakeCo',
                'ingredients_text': 'Sugar.',
                'nutriments': {
                  'energy-kcal_100g': 480,
                  'sugars_100g': 28.0,
                  'saturated-fat_100g': 10.0,
                  'sodium_100g': 0.35,
                  'fiber_100g': 1.5,
                  'proteins_100g': 5.0,
                },
                'nova_group': 4,
                'nutriscore_grade': 'e',
              },
            }),
            200,
          ));
      ApiService.setOffServiceForTesting(OpenFoodFactsService(client: client));

      late MissingIngredientsException caught;
      try {
        await ApiService.scanBarcode(barcode: '8901234567890');
        fail('Expected MissingIngredientsException');
      } on MissingIngredientsException catch (e) {
        caught = e;
      }

      final ctx = caught.toFallbackContext();
      expect(ctx.barcode, '8901234567890');
      expect(ctx.productName, 'High-Sugar Cookie');
      expect(ctx.hasOffNutriments, isTrue);
      expect(ctx.nutriments!['sugars_100g'], 28.0);
      expect(ctx.offData?.novaGroup, 4);

      // Simulate OCR text + merge with OFF nutriments (plus diabetes profile)
      await UserProfileService().saveProfile(
        UserProfileModel(
          healthConditions: ['diabetes'],
        ),
      );
      final mergedProduct = await ApiService.analyzeIngredients(
        ingredients: 'Wheat flour, sugar, palm oil, salt, milk',
        productName: ctx.productName,
        brand: ctx.brand,
        nutriments: ctx.nutriments,
        existingOffData: ctx.offData,
        barcode: ctx.barcode,
        scanSource: 'label photo',
        enableOnlineFallback: false,
      );

      expect(mergedProduct.analysis!.nutritionAvailable, isTrue);
      expect(mergedProduct.analysis!.displayScanSource, 'label photo');
      expect(mergedProduct.verdict, Verdict.avoid);
      expect(
        mergedProduct.verdictReasons
            .any((r) => r.contains('28') && r.contains('diabetes')),
        isTrue,
        reason: 'Expected sugar/diabetes reason in ${mergedProduct.verdictReasons}',
      );

      // Re-analyzing with current profile preserves displayScanSource
      final reanalyzed = await ApiService.reanalyzeWithCurrentProfile(mergedProduct);
      expect(reanalyzed.analysis!.displayScanSource, 'label photo');
    });

    test('barcode scan with valid >=10-char ingredients sets Source: Open Food Facts', () async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 1,
              'product': {
                'product_name': 'Plain Oats',
                'brands': 'Quaker',
                'ingredients_text': '100% whole grain rolled oats',
                'nutriments': {
                  'energy-kcal_100g': 370,
                  'sugars_100g': 1.0,
                  'saturated-fat_100g': 1.2,
                  'sodium_100g': 0.01,
                  'fiber_100g': 10.0,
                  'proteins_100g': 13.0,
                },
              },
            }),
            200,
          ));
      ApiService.setOffServiceForTesting(OpenFoodFactsService(client: client));

      final product = await ApiService.scanBarcode(barcode: '111222333');
      expect(product.analysis!.displayScanSource, 'Open Food Facts');
    });
  });

  group('UI flows, Web fallback, /ocr route, and Result Source display', () {
    testWidgets('Bottom sheet "Ingredients not found. Scan the label?" opens /ocr and completes Web paste/edit -> /product', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    showMissingIngredientsOcrSheet(
                      context,
                      barcode: '890999',
                      fallbackContext: const OcrFallbackContext(
                        barcode: '890999',
                        productName: 'Partial Biscuit',
                        brand: 'BakeCo',
                        nutriments: {
                          'energy-kcal_100g': 470,
                          'sugars_100g': 24.0,
                          'saturated-fat_100g': 9.0,
                          'sodium_100g': 0.35,
                          'fiber_100g': 1.5,
                          'proteins_100g': 5.0,
                        },
                      ),
                    );
                  },
                  child: const Text('Trigger Sheet'),
                ),
              ),
            ),
          ),
          onGenerateRoute: (settings) {
            if (settings.name == '/ocr') {
              final ctx = settings.arguments as OcrFallbackContext?;
              return MaterialPageRoute(
                builder: (_) => OcrScannerScreen(
                  fallbackContext: ctx,
                  forceWebFallback: true,
                ),
              );
            }
            if (settings.name == '/product') {
              final product = settings.arguments as ProductModel;
              return MaterialPageRoute(
                builder: (_) => ProductResultScreen(product: product),
              );
            }
            return null;
          },
        ),
      );

      // 1. Trigger bottom sheet
      await tester.tap(find.text('Trigger Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Ingredients not found. Scan the label?'), findsOneWidget);
      expect(find.text('Scan the label'), findsOneWidget);

      // 2. Tap "Scan the label" -> navigates to /ocr (Web fallback)
      await tester.tap(find.text('Scan the label'));
      await tester.pumpAndSettle();

      expect(find.text('Label Ingredients'), findsOneWidget);
      expect(
        find.textContaining('Nutrition facts from Open Food Facts'),
        findsOneWidget,
      );
      expect(find.text('Partial Biscuit'), findsOneWidget);

      // 3. Edit/enter recognised ingredients text & analyse -> navigates to /product
      final ingField = find.byWidgetPredicate(
        (w) => w is TextField && (w.maxLines ?? 1) > 1,
      );
      await tester.enterText(ingField, 'Wheat flour, sugar, palm oil, milk');
      await tester.ensureVisible(find.text('Analyze Ingredients'));
      await tester.tap(find.text('Analyze Ingredients'));
      await tester.pumpAndSettle();

      // 4. Verify Result screen shows Source: label photo + merged OFF nutrition
      expect(find.text('Source: label photo'), findsOneWidget);
      expect(
        find.text('Nutrition values merged from Open Food Facts'),
        findsOneWidget,
      );
      expect(find.text('Product Quality'), findsOneWidget);
    });

    testWidgets('Scan tab "Scan Label" button navigates to /ocr route cleanly', (tester) async {
      bool pushedOcr = false;
      await tester.pumpWidget(
        MaterialApp(
          home: const ScanScreen(),
          onGenerateRoute: (settings) {
            if (settings.name == '/ocr') {
              pushedOcr = true;
              return MaterialPageRoute(
                builder: (_) => const OcrScannerScreen(forceWebFallback: true),
              );
            }
            return null;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Scan Label'));
      await tester.pumpAndSettle();
      expect(pushedOcr, isTrue);
      expect(find.text('Label Ingredients'), findsOneWidget);
    });

    testWidgets('ProductResultScreen displays Source: Open Food Facts for OFF barcode scans', (tester) async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'status': 1,
              'product': {
                'product_name': 'Rolled Oats',
                'brands': 'Quaker',
                'ingredients_text': 'Whole grain rolled oats',
                'nutriments': {
                  'energy-kcal_100g': 370,
                  'sugars_100g': 1.0,
                  'saturated-fat_100g': 1.2,
                  'sodium_100g': 0.01,
                  'fiber_100g': 10.0,
                  'proteins_100g': 13.0,
                },
              },
            }),
            200,
          ));
      ApiService.setOffServiceForTesting(OpenFoodFactsService(client: client));

      final product = await ApiService.scanBarcode(barcode: '999888777');
      await tester.pumpWidget(
        MaterialApp(home: ProductResultScreen(product: product)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Source: Open Food Facts'), findsOneWidget);
    });
  });
}

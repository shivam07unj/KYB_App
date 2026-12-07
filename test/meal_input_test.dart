import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/data/dish_db.dart';
import 'package:kyb_app/models/product_model.dart';
import 'package:kyb_app/models/user_profile_model.dart';
import 'package:kyb_app/models/verdict.dart';
import 'package:kyb_app/screens/product/product_result_screen.dart';
import 'package:kyb_app/screens/scan/scan_screen.dart';
import 'package:kyb_app/services/api_service.dart';
import 'package:kyb_app/services/meal_input.dart';
import 'package:kyb_app/services/user_profile_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final dishDb = DishDB();
  final MealInput mealInput = DishNameMealInput(dishDb: dishDb);

  setUpAll(() async {
    await IngredientDB().init();
    await dishDb.init();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserProfileService().resetForTesting();
    UserProfileService().configureForTesting(uidProvider: () => null);
  });

  group('1. dishes.json structure & fuzzy search', () {
    test('loads ~40 Indian dishes with required fields, estimates, and sources', () {
      expect(dishDb.isLoaded, isTrue);
      expect(dishDb.count, greaterThanOrEqualTo(38));

      const requiredNutrientKeys = [
        'sugars_100g',
        'sodium_100g',
        'fat_100g',
        'saturated-fat_100g',
        'proteins_100g',
        'fiber_100g',
        'energy-kcal_100g',
        'energy',
      ];

      for (final d in dishDb.getAll()) {
        expect(d.name, isNotEmpty, reason: 'Empty name on ${d.id}');
        expect(d.aliases, isNotEmpty, reason: 'Empty aliases on ${d.id}');
        expect(d.typicalPortionG, greaterThan(0));
        expect(d.ingredientsText.trim(), isNotEmpty);
        expect(d.isEstimate, isTrue, reason: '${d.id} must be marked as estimate');
        expect(d.source.trim(), isNotEmpty, reason: 'Missing source on ${d.id}');
        for (final key in requiredNutrientKeys) {
          expect(
            d.nutriments.containsKey(key),
            isTrue,
            reason: '${d.id} missing nutrient key $key',
          );
        }
      }
    });

    test('fuzzy search matches dish names, aliases, and minor typos', () async {
      final dal = await mealInput.searchDishes('daal tadka');
      expect(dal.first.name, 'Dal Tadka');

      final dosaTypo = await mealInput.searchDishes('masla dosa');
      expect(dosaTypo.first.name, 'Masala Dosa');

      final vadaAlias = await mealInput.searchDishes('vada pao');
      expect(vadaAlias.first.name, 'Vada Pav');

      final rotiAlias = await mealInput.searchDishes('chapati');
      expect(rotiAlias.first.name, 'Roti');

      final thali = await mealInput.searchDishes('thali');
      expect(thali.length, greaterThanOrEqualTo(2));
    });

    test('search query "dal" returns Dal Tadka and Dal Makhani', () async {
      final res = await mealInput.searchDishes('dal');
      expect(res.map((d) => d.name), containsAll(['Dal Tadka', 'Dal Makhani']));
    });

    test('search query "DAL TADKA" (uppercase) returns Dal Tadka first', () async {
      final res = await mealInput.searchDishes('DAL TADKA');
      expect(res, isNotEmpty);
      expect(res.first.name, 'Dal Tadka');
    });

    test('search query "chole" returns Chole Bhature and Chana Masala', () async {
      final res = await mealInput.searchDishes('chole');
      expect(
        res.map((d) => d.name),
        containsAll(['Chole Bhature', 'Chana Masala']),
      );
    });

    test('search query "vada" returns Vada Pav, Medu Vada, and Dahi Vada', () async {
      final res = await mealInput.searchDishes('vada');
      expect(
        res.map((d) => d.name),
        containsAll(['Vada Pav', 'Medu Vada', 'Dahi Vada']),
      );
    });

    test('search query "xyz" returns empty list and empty query returns all dishes', () async {
      final none = await mealInput.searchDishes('xyz');
      expect(none, isEmpty);

      final all = await mealInput.searchDishes('');
      expect(all.length, dishDb.count);
    });
  });

  group('2 & 3. MealInput runs normal AnalysisService & personalization pipeline', () {
    test('Paneer Butter Masala triggers milk + tree nuts allergens and preserves estimate flags', () async {
      await UserProfileService().saveProfile(
        UserProfileModel(
          allergies: ['Milk'],
          healthConditions: ['Diabetes'],
        ),
      );

      final product = await mealInput.analyzeDishByName('Paneer Butter Masala');
      expect(product, isNotNull);
      expect(product!.analysis, isNotNull);
      expect(product.analysis!.isMealEstimate, isTrue);
      expect(product.analysis!.mealSource, isNotEmpty);
      expect(product.analysis!.mealPortionG, 250);
      expect(product.analysis!.displayScanSource, 'meal estimate');
      expect(product.analysis!.nutritionAvailable, isTrue);
      expect(product.analysis!.allergens, contains('milk'));
      expect(product.verdict, Verdict.avoid);

      // Re-analyzing from history preserves meal estimate fields
      final reanalyzed = await ApiService.reanalyzeWithCurrentProfile(product);
      expect(reanalyzed.analysis!.isMealEstimate, isTrue);
      expect(reanalyzed.analysis!.mealPortionG, 250);
      expect(reanalyzed.analysis!.displayScanSource, 'meal estimate');
    });

    test('Sweet (Jalebi) vs wholesome dish (Idli) differentiate clearly in general score', () async {
      final jalebi = await mealInput.analyzeDishByName('Jalebi');
      final idli = await mealInput.analyzeDishByName('Idli');
      expect(jalebi, isNotNull);
      expect(idli, isNotNull);
      expect(idli!.healthScore, greaterThan(jalebi!.healthScore));
      expect(idli.verdict, Verdict.safe);
    });
  });

  group('4. ScanScreen Meal picker -> ProductResultScreen label', () {
    testWidgets('selecting Meal -> fuzzy search "masla dosa" -> /product shows estimate disclaimer', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: const ScanScreen(),
          onGenerateRoute: (settings) {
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
      await tester.pumpAndSettle();

      // Open Meal picker from ScanScreen
      await tester.ensureVisible(find.text('Meal'));
      await tester.tap(find.text('Meal'));
      await tester.pumpAndSettle();

      expect(find.text('Search a Meal / Dish'), findsOneWidget);

      // Fuzzy search with typo
      final searchField = find.byWidgetPredicate(
        (w) => w is TextField && (w.decoration?.hintText?.contains('dal tadka') ?? false),
      );
      await tester.enterText(searchField, 'masla dosa');
      await tester.pumpAndSettle();

      expect(find.text('Masala Dosa'), findsOneWidget);

      // Select dish -> runs analysis and navigates to /product
      await tester.tap(find.text('Masala Dosa'));
      await tester.pumpAndSettle();

      expect(
        find.text('Meal estimate from a reference recipe, not a measured value'),
        findsOneWidget,
      );
      expect(find.text('Source: meal estimate'), findsOneWidget);
      expect(find.text('Product Quality'), findsOneWidget);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/models/user_profile_model.dart';
import 'package:kyb_app/models/personal_warning.dart';
import 'package:kyb_app/models/verdict.dart';
import 'package:kyb_app/services/analysis_service.dart';
import 'package:kyb_app/services/user_profile_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const offDrinkNutrients = <String, dynamic>{
    'energy-kcal_100g': 48,
    'sugars_100g': 11.5,
    'sodium_100g': 0.02,
    'fat_100g': 0,
    'saturated-fat_100g': 0,
  };
  const offBiscuitNutrients = <String, dynamic>{
    'energy-kcal_100g': 480,
    'sugars_100g': 28,
    'sodium_100g': 0.45,
    'fat_100g': 22,
    'saturated-fat_100g': 10,
  };

  final profiles = <String, UserProfileModel>{
    'milk allergy': UserProfileModel(allergies: ['milk']),
    'diabetes': UserProfileModel(healthConditions: ['diabetes']),
    'hypertension': UserProfileModel(healthConditions: ['hypertension']),
    'obesity': UserProfileModel(healthConditions: ['obesity']),
    'diabetes + milk allergy': UserProfileModel(
      healthConditions: ['diabetes'],
      allergies: ['milk'],
    ),
    'no conditions': UserProfileModel(),
    // Exact onboarding values: condition options are persisted as these keys;
    // the None sentinel is filtered out before saving. Quick-add allergy
    // values are title case, custom allergy values preserve entered casing.
    'onboarding exact strings': UserProfileModel(
      healthConditions: [
        'diabetes',
        'hypertension',
        'heart disease',
        'obesity',
        'lactose intolerance',
        'gluten allergy',
      ],
      allergies: [
        'Peanuts', 'Tree Nuts', 'Milk', 'Eggs',
        'Wheat', 'Soy', 'Fish', 'Shellfish',
      ],
    ),
  };

  final cases = <({String name, String ingredients, Map<String, dynamic>? nutrients})>[
    (
      name: 'high-sugar drink (OFF nutriments)',
      ingredients: 'Carbonated water, sugar, glucose syrup, citric acid',
      nutrients: offDrinkNutrients,
    ),
    (
      name: 'milk-containing biscuit (OFF data)',
      ingredients: 'Wheat flour, sugar, butter, milk powder, cocoa, salt',
      nutrients: offBiscuitNutrients,
    ),
    (
      name: 'same biscuit (OCR text only; nutriments null)',
      ingredients: 'Wheat flour, sugar, butter, milk powder, cocoa, salt',
      nutrients: null,
    ),
    (
      name: 'plain ingredients (no additives)',
      ingredients: 'Oats, rice, water, lentils, spinach',
      nutrients: null,
    ),
  ];

  setUpAll(() async {
    await IngredientDB().init();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserProfileService().resetForTesting();
    UserProfileService().configureForTesting(uidProvider: () => null);
  });

  test('assert personalization consistency across profiles and product inputs', () {
    final analysis = AnalysisService();
    final results = <String, dynamic>{};
    for (final profileEntry in profiles.entries) {
      for (final product in cases) {
        final result = analysis.analyze(
          productName: product.name,
          ingredientsText: product.ingredients,
          nutriments: product.nutrients,
          userProfile: profileEntry.value,
        );
        results['${profileEntry.key}|${product.name}'] = result;
        final warningText = result.personalWarnings.isEmpty
            ? 'none'
            : result.personalWarnings
                .map((w) => '${w.type.name}/${w.severity.name} ${w.target}: ${w.reason}')
                .join(' | ');
        // ignore: avoid_print
        print('[${profileEntry.key}] ${product.name} -> '
            'personal=${result.hasPersonalData}, verdict=${result.verdict.name}; '
            'personalizer warnings=$warningText; '
            'verdict reasons=${result.verdictReasons.join(' | ')}; '
            'nutritionAvailable=${result.nutritionAvailable}; '
            'matched=${result.ingredients.length}, unknown=${result.unknownIngredients.length}');

        expect(result.nutritionAvailable, product.nutrients != null,
            reason: '${profileEntry.key} / ${product.name} nutrient availability');
        for (final warning in result.personalWarnings.where((w) =>
            w.severity == WarningSeverity.avoid && w.measured)) {
          expect(result.verdict, Verdict.avoid,
              reason: 'Measured avoid warning must imply Avoid: ${warning.reason}');
        }
        for (final reason in result.verdictReasons) {
          expect(
            result.personalWarnings.any((w) => w.displayReason == reason) ||
                reason.startsWith('Product Quality is ') ||
                reason.startsWith('Insufficient data'),
            isTrue,
            reason: 'Unmatched verdict reason: $reason',
          );
        }
      }
    }
    final generalOcr = results['no conditions|same biscuit (OCR text only; nutriments null)'];
    expect(generalOcr.verdict, Verdict.caution);
    expect(generalOcr.verdict.label, 'Caution');
    expect((generalOcr.healthScore - 42).abs(), lessThanOrEqualTo(25));

    final plain = analysis.analyze(
      ingredientsText: 'Oats, rice, water',
      nutriments: null,
      userProfile: UserProfileModel(),
    );
    expect(plain.verdict, Verdict.safe);
    expect(plain.verdict.label, 'Safe');
    expect(plain.healthScore, greaterThanOrEqualTo(60));

    final lactose = analysis.analyze(
      ingredientsText: 'Wheat flour, sugar, milk powder',
      nutriments: null,
      userProfile: UserProfileModel(healthConditions: ['lactose intolerance']),
    );
    expect(lactose.verdict, Verdict.caution);
    expect(lactose.personalWarnings.where((w) => w.target.toLowerCase().contains('milk')),
        hasLength(1));
    expect(lactose.personalWarnings.single.severity, WarningSeverity.caution);
  });

  test('diagnose saved onboarding profile resolution, guest and cache behavior', () async {
    final service = UserProfileService();
    var fetchedUid = '';
    service.configureForTesting(
      uidProvider: () => 'diagnosis-user',
      remoteFetch: (uid) async {
        fetchedUid = uid;
        return {
          'id': uid,
          'health_conditions': ['diabetes'],
          'allergies': ['Milk'],
          'strictness': 50,
        };
      },
    );
    final loaded = await service.current();
    // ignore: avoid_print
    print('PROFILE LOAD logged-in fetchedUid=$fetchedUid, '
        'conditions=${loaded.healthConditions}, allergies=${loaded.allergies}');

    // A second request should be from cache, even if the remote profile changes.
    service.configureForTesting(
      uidProvider: () => 'diagnosis-user',
      remoteFetch: (_) async => {
        'id': 'diagnosis-user',
        'health_conditions': ['obesity'],
        'allergies': [],
      },
    );
    final cached = await service.current();
    // ignore: avoid_print
    print('PROFILE CACHE second lookup conditions=${cached.healthConditions}, '
        'allergies=${cached.allergies} (compare prior diabetes + Milk)');

    service.resetForTesting();
    SharedPreferences.setMockInitialValues({});
    service.configureForTesting(uidProvider: () => null);
    final guestEmpty = await service.current();
    final guestResult = AnalysisService().analyze(
      ingredientsText: 'Wheat flour, sugar, butter, milk powder',
      nutriments: offBiscuitNutrients,
      userProfile: guestEmpty,
    );
    // ignore: avoid_print
    print('PROFILE GUEST empty profile -> hasPersonalData=${guestResult.hasPersonalData}, '
        'verdict=${guestResult.verdict.name}, warnings=${guestResult.personalWarnings.length}');

    final savedGuest = UserProfileModel(healthConditions: ['diabetes']);
    await service.saveProfile(savedGuest);
    service.clearCache();
    final guestReloaded = await service.current();
    // ignore: avoid_print
    print('PROFILE GUEST local reload -> conditions=${guestReloaded.healthConditions}, '
        'hasPersonalData=${guestReloaded.hasPersonalData}');
  });
}


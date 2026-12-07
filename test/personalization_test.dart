import 'package:flutter_test/flutter_test.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/engine/allergen_detector.dart';
import 'package:kyb_app/engine/ingredient_parser.dart';
import 'package:kyb_app/engine/personalizer.dart';
import 'package:kyb_app/models/ingredient_model.dart';
import 'package:kyb_app/models/personal_warning.dart';
import 'package:kyb_app/models/user_profile_model.dart';
import 'package:kyb_app/services/analysis_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AnalysisService analysisService;
  late AllergenDetector allergenDetector;

  setUpAll(() async {
    await IngredientDB().init();
    analysisService = AnalysisService();
    allergenDetector = AllergenDetector();
  });

  group('6 Conditions: 3 positive + 3 negative cases each', () {
    final conditionCases = <String, ({
      List<({String label, String text, Map<String, dynamic>? nutriments})> positives,
      List<({String label, String text, Map<String, dynamic>? nutriments})> negatives,
    })>{
      'diabetes': (
        positives: [
          (
            label: 'table sugar + HFCS',
            text: 'Carbonated water, high fructose corn syrup, sugar',
            nutriments: null,
          ),
          (
            label: 'maltodextrin + dextrose',
            text: 'Corn starch, maltodextrin, dextrose',
            nutriments: null,
          ),
          (
            label: 'red sugar nutrition flag only',
            text: 'Water, citric acid',
            nutriments: {'sugars_100g': 20.0},
          ),
        ],
        negatives: [
          (
            label: 'plain water (previous false positive)',
            text: 'Oats, rice, water',
            nutriments: null,
          ),
          (
            label: 'caramel color (previous false positive)',
            text: 'Carbonated water, caramel color, citric acid',
            nutriments: null,
          ),
          (
            label: 'low-sugar savory snack',
            text: 'Corn, sunflower oil, salt',
            nutriments: {'sugars_100g': 1.0},
          ),
        ],
      ),
      'hypertension': (
        positives: [
          (
            label: 'salt + MSG in OCR mode',
            text: 'Wheat flour, salt, monosodium glutamate',
            nutriments: null,
          ),
          (
            label: 'sodium benzoate + baking soda',
            text: 'Water, citric acid, sodium benzoate, baking soda',
            nutriments: null,
          ),
          (
            label: 'red sodium nutrition flag',
            text: 'Oats, water',
            nutriments: {'sodium_100g': 0.8},
          ),
        ],
        negatives: [
          (
            label: 'plain oats and water',
            text: 'Oats, water',
            nutriments: {'sodium_100g': 0.02},
          ),
          (
            label: 'sweet fruit snack without sodium',
            text: 'Apple, cinnamon, citric acid',
            nutriments: null,
          ),
          (
            label: 'potassium sorbate (non-sodium preservative)',
            text: 'Water, potassium sorbate, ascorbic acid',
            nutriments: null,
          ),
        ],
      ),
      'heart disease': (
        positives: [
          (
            label: 'palm oil + salt',
            text: 'Wheat flour, palm oil, salt',
            nutriments: null,
          ),
          (
            label: 'partially hydrogenated oil',
            text: 'Sugar, partially hydrogenated oil, cocoa',
            nutriments: null,
          ),
          (
            label: 'red saturated fat + red sodium flags',
            text: 'Oats, water',
            nutriments: {'saturated-fat_100g': 8.0, 'sodium_100g': 0.9},
          ),
        ],
        negatives: [
          (
            label: 'oats, olive oil, water',
            text: 'Oats, olive oil, water',
            nutriments: {'saturated-fat_100g': 1.0, 'sodium_100g': 0.01},
          ),
          (
            label: 'sunflower oil and rice',
            text: 'Rice, sunflower oil, turmeric',
            nutriments: null,
          ),
          (
            label: 'avocado and cocoa (butter fruit homonym)',
            text: 'Avocado, cocoa, water',
            nutriments: null,
          ),
        ],
      ),
      'obesity': (
        positives: [
          (
            label: 'butter + ghee + sugar',
            text: 'Wheat flour, butter, ghee, sugar',
            nutriments: null,
          ),
          (
            label: 'palm oil + hydrogenated vegetable oil',
            text: 'Palm oil, hydrogenated vegetable oil, salt',
            nutriments: null,
          ),
          (
            label: 'red fat + red sugar flags',
            text: 'Oats, water',
            nutriments: {'fat_100g': 24.0, 'sugars_100g': 18.0},
          ),
        ],
        negatives: [
          (
            label: 'oats, rice, water',
            text: 'Oats, rice, water',
            nutriments: {'fat_100g': 2.0, 'sugars_100g': 1.0},
          ),
          (
            label: 'olive oil + green vegetables',
            text: 'Spinach, olive oil, garlic',
            nutriments: null,
          ),
          (
            label: 'peanut butter (not dairy butter)',
            text: 'Peanuts, salt',
            nutriments: null,
          ),
        ],
      ),
      'lactose intolerance': (
        positives: [
          (
            label: 'milk and skimmed milk powder',
            text: 'Wheat flour, skimmed milk powder, sugar',
            nutriments: null,
          ),
          (
            label: 'whey + paneer inside text',
            text: 'Paneer, whey, salt',
            nutriments: null,
          ),
          (
            label: 'lactose inside parenthesised chocolate',
            text: 'Chocolate (sugar, cocoa butter, milk solids)',
            nutriments: null,
          ),
        ],
        negatives: [
          (
            label: 'almond milk (plant milk)',
            text: 'Almond milk, water, sugar',
            nutriments: null,
          ),
          (
            label: 'oat milk + coconut milk + dairy-free',
            text: 'Oat milk, coconut milk, dairy-free cocoa',
            nutriments: null,
          ),
          (
            label: 'cocoa butter + peanut butter',
            text: 'Cocoa, cocoa butter, peanut butter',
            nutriments: null,
          ),
        ],
      ),
      'gluten allergy': (
        positives: [
          (
            label: 'wheat flour',
            text: 'Wheat flour, water, salt',
            nutriments: null,
          ),
          (
            label: 'maida and semolina/suji',
            text: 'Maida, suji, palm oil',
            nutriments: null,
          ),
          (
            label: 'barley malt extract',
            text: 'Rice, malt extract, salt',
            nutriments: null,
          ),
        ],
        negatives: [
          (
            label: 'oats (previous false positive)',
            text: 'Oats, rice, water',
            nutriments: null,
          ),
          (
            label: 'explicit gluten-free oats',
            text: 'Gluten-free oats, honey, almonds',
            nutriments: null,
          ),
          (
            label: 'buckwheat and corn',
            text: 'Buckwheat, corn, salt',
            nutriments: null,
          ),
        ],
      ),
    };

    for (final entry in conditionCases.entries) {
      final condition = entry.key;
      final profile = UserProfileModel(healthConditions: [condition]);

      test('condition "$condition" handles 3 positive and 3 negative cases', () {
        for (final pos in entry.value.positives) {
          final res = analysisService.analyze(
            ingredientsText: pos.text,
            nutriments: pos.nutriments,
            userProfile: profile,
          );
          expect(
            res.personalWarnings.where((w) => w.type == PersonalWarningType.condition),
            isNotEmpty,
            reason: 'Expected positive warning for $condition on "${pos.label}"',
          );
          if (condition == 'gluten allergy') {
            expect(
              res.personalWarnings.first.severity,
              WarningSeverity.avoid,
              reason: 'gluten allergy must have Avoid severity',
            );
          }
          if (condition == 'lactose intolerance') {
            expect(
              res.personalWarnings.first.severity,
              WarningSeverity.caution,
              reason: 'lactose intolerance alone must have Caution severity',
            );
          }
        }

        for (final neg in entry.value.negatives) {
          final res = analysisService.analyze(
            ingredientsText: neg.text,
            nutriments: neg.nutriments,
            userProfile: profile,
          );
          expect(
            res.personalWarnings,
            isEmpty,
            reason: 'Expected NO warnings for $condition on "${neg.label}", got ${res.warnings}',
          );
        }
      });
    }
  });

  group('8 Allergies: 3 positive + 3 negative cases each', () {
    final allergyCases = <String, ({
      List<({String label, String text})> positives,
      List<({String label, String text})> negatives,
    })>{
      'peanuts': (
        positives: [
          (label: 'roasted peanut', text: 'Roasted peanut, salt'),
          (label: 'peanut butter', text: 'Wheat flour, peanut butter, sugar'),
          (label: 'groundnut / arachis', text: 'Groundnut oil, spices'),
        ],
        negatives: [
          (label: 'almonds and cashews', text: 'Almonds, cashews, sugar'),
          (label: 'sunflower seeds', text: 'Sunflower seeds, sea salt'),
          (label: 'peanut-free snack', text: 'Corn, salt (peanut-free)'),
        ],
      ),
      'tree nuts': (
        positives: [
          (label: 'almonds', text: 'Oats, almonds, honey'),
          (label: 'cashew and pistachio', text: 'Milk, cashew, pistachio'),
          (label: 'walnut, hazelnut, pecan', text: 'Chocolate (walnut, hazelnut, pecan)'),
        ],
        negatives: [
          (label: 'peanuts (legume)', text: 'Peanuts, salt'),
          (label: 'coconut and nutmeg', text: 'Coconut milk, nutmeg, sugar'),
          (label: 'butternut squash', text: 'Butternut squash, olive oil'),
        ],
      ),
      'milk': (
        positives: [
          (label: 'skimmed milk powder + butter', text: 'Wheat flour, skimmed milk powder, butter'),
          (label: 'whey + casein + ghee', text: 'Ghee, whey, casein'),
          (label: 'paneer / khoya / malai / curd', text: 'Paneer, khoya, malai, curd'),
        ],
        negatives: [
          (label: 'almond milk (false positive regression)', text: 'Almond milk, sugar, salt'),
          (label: 'oat milk + coconut milk + dairy free', text: 'Oat milk, coconut milk, dairy-free chocolate'),
          (label: 'cocoa butter + peanut butter', text: 'Cocoa butter, peanut butter, sugar'),
        ],
      ),
      'eggs': (
        positives: [
          (label: 'whole egg', text: 'Wheat flour, egg, sugar'),
          (label: 'albumin / albumen', text: 'Water, albumen, salt'),
          (label: 'mayonnaise', text: 'Bread, mayonnaise, mustard'),
        ],
        negatives: [
          (label: 'eggplant', text: 'Eggplant, olive oil, salt'),
          (label: 'eggless cake', text: 'Eggless cake mix, wheat flour, sugar'),
          (label: 'sunflower lecithin', text: 'Cocoa, sugar, sunflower lecithin'),
        ],
      ),
      'wheat': (
        positives: [
          (label: 'wheat flour', text: 'Wheat flour, sugar, palm oil'),
          (label: 'maida / atta / rava', text: 'Maida, atta, rava, salt'),
          (label: 'barley malt and rye', text: 'Rye, barley, malt extract'),
        ],
        negatives: [
          (label: 'oats and rice (false positive regression)', text: 'Oats, rice, water'),
          (label: 'gluten-free flour', text: 'Gluten-free rice flour, tapioca'),
          (label: 'buckwheat', text: 'Buckwheat, honey, water'),
        ],
      ),
      'soy': (
        positives: [
          (label: 'soy lecithin', text: 'Cocoa, sugar, soy lecithin'),
          (label: 'soya protein and tofu', text: 'Water, tofu, soya protein'),
          (label: 'soybean oil and miso', text: 'Miso, soybean oil, salt'),
        ],
        negatives: [
          (label: 'sunflower lecithin', text: 'Cocoa, sugar, sunflower lecithin'),
          (label: 'olive oil and peas', text: 'Green peas, olive oil, salt'),
          (label: 'soy-free sauce', text: 'Coconut aminos (soy-free), water'),
        ],
      ),
      'fish': (
        positives: [
          (label: 'fish sauce', text: 'Water, fish sauce, salt'),
          (label: 'anchovy and tuna', text: 'Tuna, anchovy, olive oil'),
          (label: 'salmon and cod', text: 'Salmon, cod, lemon'),
        ],
        negatives: [
          (label: 'shrimp and crab (shellfish)', text: 'Shrimp, crab, butter'),
          (label: 'seaweed and tofu', text: 'Seaweed, tofu, sesame'),
          (label: 'fish-free omega oil', text: 'Algal oil (fish-free), water'),
        ],
      ),
      'shellfish': (
        positives: [
          (label: 'shrimp and prawn', text: 'Shrimp, prawn, garlic'),
          (label: 'crab and lobster', text: 'Crab, lobster, butter'),
          (label: 'clam, oyster, squid', text: 'Clam, oyster, squid'),
        ],
        negatives: [
          (label: 'salmon and cod (finfish)', text: 'Salmon, cod, salt'),
          (label: 'mushrooms and tofu', text: 'Shiitake mushroom, tofu, soy sauce'),
          (label: 'shellfish-free broth', text: 'Vegetable broth (shellfish-free), salt'),
        ],
      ),
    };

    for (final entry in allergyCases.entries) {
      final allergy = entry.key;
      final profile = UserProfileModel(allergies: [allergy]);

      test('allergy "$allergy" handles 3 positive and 3 negative cases', () {
        for (final pos in entry.value.positives) {
          final res = analysisService.analyze(
            ingredientsText: pos.text,
            userProfile: profile,
          );
          expect(
            res.personalWarnings.where((w) => w.type == PersonalWarningType.allergen),
            isNotEmpty,
            reason: 'Expected allergen warning for "$allergy" on "${pos.label}"',
          );
          expect(res.personalWarnings.first.severity, WarningSeverity.avoid);
        }

        for (final neg in entry.value.negatives) {
          final res = analysisService.analyze(
            ingredientsText: neg.text,
            userProfile: profile,
          );
          expect(
            res.personalWarnings,
            isEmpty,
            reason: 'Expected NO warnings for "$allergy" on "${neg.label}", got ${res.warnings}',
          );
        }
      });
    }
  });

  group('Parser parentheses, advisory clauses, custom allergies, & no-effects rule', () {
    test('parses parenthesised sub-ingredients instead of deleting them', () {
      const text = 'Chocolate (sugar, cocoa butter, milk solids), salt';
      final parsed = IngredientParser(IngredientDB()).parse(text);
      final names = parsed.matched.map((e) => e.name).toList();
      expect(names, containsAll(['Chocolate', 'Sugar', 'Milk Solids', 'Salt']));

      final milkRes = analysisService.analyze(
        ingredientsText: text,
        userProfile: UserProfileModel(allergies: ['milk']),
      );
      expect(milkRes.personalWarnings, isNotEmpty);

      final diabetesRes = analysisService.analyze(
        ingredientsText: text,
        userProfile: UserProfileModel(healthConditions: ['diabetes']),
      );
      expect(diabetesRes.personalWarnings.any((w) => w.target == 'Sugar'), isTrue);
    });

    test('parses contains vs may contain / traces of / facility clauses', () {
      const text =
          'Oats, water. Contains: soy. May contain traces of peanuts. Made in a facility that handles sesame and mustard.';
      final det = allergenDetector.detectDetailed(const [], text);

      expect(det.contains, contains('soy'));
      expect(det.contains, isNot(contains('peanut')));
      expect(det.mayContain, containsAll(['peanut', 'sesame', 'mustard']));

      final peanutRes = analysisService.analyze(
        ingredientsText: text,
        userProfile: UserProfileModel(allergies: ['peanuts']),
      );
      expect(peanutRes.personalWarnings, hasLength(1));
      expect(peanutRes.personalWarnings.first.severity, WarningSeverity.caution);
      expect(peanutRes.personalWarnings.first.reason.toLowerCase(), contains('may contain'));
    });

    test('lactose intolerance is Caution alone, Avoid when combined with milk allergy', () {
      const text = 'Wheat flour, milk solids, sugar';
      final lactoseOnly = analysisService.analyze(
        ingredientsText: text,
        userProfile: UserProfileModel(healthConditions: ['lactose intolerance']),
      );
      expect(lactoseOnly.personalWarnings.single.severity, WarningSeverity.caution);

      final lactosePlusMilk = analysisService.analyze(
        ingredientsText: text,
        userProfile: UserProfileModel(
          healthConditions: ['lactose intolerance'],
          allergies: ['milk'],
        ),
      );
      expect(
        lactosePlusMilk.personalWarnings.every((w) => w.severity == WarningSeverity.avoid),
        isTrue,
      );
    });

    test('custom allergy normalizes plurals/synonyms and falls back to word-boundary match', () {
      // Synonym + plural normalization: "cashews" -> tree nuts, "til" -> sesame
      expect(AllergenDetector.resolveGroup('cashews'), 'tree nuts');
      expect(AllergenDetector.resolveGroup('til'), 'sesame');
      expect(AllergenDetector.resolveGroup('maida'), 'gluten/wheat');

      final sesameRes = analysisService.analyze(
        ingredientsText: 'Bread, til seeds, salt',
        userProfile: UserProfileModel(allergies: ['til']),
      );
      expect(sesameRes.personalWarnings, isNotEmpty);

      // Unknown custom allergy fallback ("kiwi") with word boundary + negation
      final kiwiPos = analysisService.analyze(
        ingredientsText: 'Apple, kiwi puree, water',
        userProfile: UserProfileModel(allergies: ['kiwi']),
      );
      expect(kiwiPos.personalWarnings, hasLength(1));
      expect(kiwiPos.personalWarnings.first.type, PersonalWarningType.allergen);
      expect(kiwiPos.personalWarnings.first.severity, WarningSeverity.avoid);

      final kiwiNeg = analysisService.analyze(
        ingredientsText: 'Apple, water (kiwi-free)',
        userProfile: UserProfileModel(allergies: ['kiwi']),
      );
      expect(kiwiNeg.personalWarnings, isEmpty);
    });

    test('free-text effects field is NEVER used for personalization or allergen decisions', () {
      final synthetic = IngredientModel(
        id: 'synthetic_herb',
        name: 'Chamomile Extract',
        aliases: const [],
        type: 'whole food',
        category: 'chemical',
        risk: RiskLevel.safe,
        shortDesc: 'Herbal extract',
        detailedDesc: 'Herbal extract',
        extra: const [],
        effects: const [
          'Contains milk, wheat, gluten, peanuts, sugar, sodium, palm oil',
          'Raises blood sugar and insulin',
        ],
        source: const [],
        confidence: 'high',
        tags: const ['whole_food'],
      );

      final warnings = Personalizer().evaluate(
        ingredients: [synthetic],
        nutritionFlags: const [],
        rawText: 'Chamomile extract',
        profile: UserProfileModel(
          healthConditions: [
            'diabetes',
            'hypertension',
            'heart disease',
            'obesity',
            'lactose intolerance',
            'gluten allergy',
          ],
          allergies: ['milk', 'peanuts', 'wheat'],
        ),
      );
      expect(warnings, isEmpty);
      expect(allergenDetector.detect([synthetic], 'Chamomile extract'), isEmpty);
    });
  });
}

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyb_app/data/db_loader.dart';
import 'package:kyb_app/models/user_profile_model.dart';
import 'package:kyb_app/screens/product/product_result_screen.dart';
import 'package:kyb_app/services/analysis_service.dart';
import 'package:kyb_app/services/api_service.dart';
import 'package:kyb_app/services/user_profile_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final profileService = UserProfileService();

  setUpAll(() async {
    await IngredientDB().init();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    profileService.resetForTesting();
  });

  tearDown(() {
    profileService.resetForTesting();
  });

  group('UserProfileModel.hasPersonalData', () {
    test('returns false when conditions and allergies are empty or whitespace', () {
      expect(UserProfileModel().hasPersonalData, isFalse);
      expect(
        UserProfileModel(
          name: 'Alex',
          age: 28,
          weightKg: 70,
          heightCm: 175,
          bmi: 22.9,
          healthConditions: ['  '],
          allergies: [''],
        ).hasPersonalData,
        isFalse,
      );
    });

    test('returns true when at least one condition or allergy is present', () {
      expect(
        UserProfileModel(healthConditions: ['diabetes']).hasPersonalData,
        isTrue,
      );
      expect(
        UserProfileModel(allergies: ['milk']).hasPersonalData,
        isTrue,
      );
    });
  });

  group('Profile loading & scan scenarios', () {
    test('1. Guest with no profile: current() returns empty profile and scan completes with no personal verdict', () async {
      profileService.configureForTesting(uidProvider: () => null);

      final profile = await profileService.current();
      expect(profile.id, isEmpty);
      expect(profile.hasPersonalData, isFalse);

      final product = await ApiService.analyzeIngredients(
        ingredients: 'Wheat flour, sugar, palm oil, skimmed milk powder, salt',
        productName: 'Milk Biscuit',
        nutriments: {
          'sugars_100g': 22.0,
          'sodium_100g': 0.7,
          'fat_100g': 22.0,
          'saturated-fat_100g': 10.0,
        },
      );

      expect(product.analysis, isNotNull);
      expect(product.analysis!.hasPersonalData, isFalse);
      expect(product.analysis!.warnings, isEmpty);
      expect(product.personalAdvice, isEmpty);
    });

    test('2. Guest with milk allergy: onboarding saves to local_profile only and scans + history re-open apply it', () async {
      var remoteUpsertCalled = false;
      profileService.configureForTesting(
        uidProvider: () => null,
        remoteUpsert: (_) async {
          remoteUpsertCalled = true;
        },
      );

      // Simulate scan done BEFORE guest onboarding
      final preOnboardingProduct = await ApiService.analyzeIngredients(
        ingredients: 'Wheat flour, sugar, skimmed milk powder',
        productName: 'Milk Biscuit',
      );
      expect(preOnboardingProduct.analysis!.hasPersonalData, isFalse);
      expect(preOnboardingProduct.analysis!.warnings, isEmpty);

      // Guest completes onboarding -> saves to 'local_profile' only
      await profileService.saveProfile(
        UserProfileModel(
          name: 'Guest User',
          allergies: ['milk'],
        ),
      );
      expect(remoteUpsertCalled, isFalse);

      // Verify persisted in SharedPreferences under 'local_profile'
      final prefs = await SharedPreferences.getInstance();
      final rawLocal = prefs.getString(UserProfileService.localProfileKey);
      expect(rawLocal, isNotNull);
      expect((jsonDecode(rawLocal!) as Map<String, dynamic>)['allergies'], ['milk']);

      // Simulate fresh app launch: clear memory cache, reload from local_profile
      profileService.clearCache();
      final loaded = await profileService.current();
      expect(loaded.name, 'Guest User');
      expect(loaded.allergies, ['milk']);
      expect(loaded.hasPersonalData, isTrue);

      // New scan uses current() automatically
      final newScan = await ApiService.analyzeIngredients(
        ingredients: 'Wheat flour, sugar, skimmed milk powder',
        productName: 'Milk Biscuit',
      );
      expect(newScan.analysis!.hasPersonalData, isTrue);
      expect(newScan.analysis!.warnings, isNotEmpty);
      expect(newScan.analysis!.warnings.first.toLowerCase(), contains('milk'));

      // History re-open refreshes the old scan against the current guest profile
      final reopened = await ApiService.reanalyzeWithCurrentProfile(preOnboardingProduct);
      expect(reopened.id, preOnboardingProduct.id);
      expect(reopened.analysis!.hasPersonalData, isTrue);
      expect(reopened.analysis!.warnings.first.toLowerCase(), contains('milk'));
    });

    test('3. Logged in then switch account: clearing cache + local_profile prevents profile leak', () async {
      String? activeUid = 'user-a';
      String? activeEmail = 'a@example.com';

      final remoteProfiles = <String, Map<String, dynamic>?>{
        'user-a': {
          'id': 'user-a',
          'name': 'User A',
          'health_conditions': ['diabetes'],
          'allergies': <String>[],
        },
        'user-b': {
          'id': 'user-b',
          'name': 'User B',
          'health_conditions': <String>[],
          'allergies': ['milk'],
        },
        'user-c': null, // New user who hasn't completed onboarding
      };

      profileService.configureForTesting(
        uidProvider: () => activeUid,
        emailProvider: () => activeEmail,
        remoteFetch: (uid) async => remoteProfiles[uid],
      );

      // User A logs in and scans
      final userAProfile = await profileService.current();
      expect(userAProfile.name, 'User A');
      expect(userAProfile.healthConditions, ['diabetes']);

      final scanA = await ApiService.analyzeIngredients(
        ingredients: 'Sugar, skimmed milk powder',
        productName: 'Sweet Milk Snack',
      );
      expect(scanA.analysis!.warnings.any((w) => w.contains('Sugar')), isTrue);
      expect(scanA.analysis!.warnings.any((w) => w.toLowerCase().contains('milk')), isFalse);

      // Switch to User B (login clears cache + local_profile)
      await profileService.clearAll();
      activeUid = 'user-b';
      activeEmail = 'b@example.com';

      expect(await profileService.hasProfile(), isTrue);
      final userBProfile = await profileService.current();
      expect(userBProfile.name, 'User B');
      expect(userBProfile.healthConditions, isEmpty);
      expect(userBProfile.allergies, ['milk']);

      final scanB = await ApiService.analyzeIngredients(
        ingredients: 'Sugar, skimmed milk powder',
        productName: 'Sweet Milk Snack',
      );
      expect(scanB.analysis!.warnings.any((w) => w.contains('Sugar')), isFalse);
      expect(scanB.analysis!.warnings.any((w) => w.toLowerCase().contains('milk')), isTrue);

      // Switch to User C (no Supabase profile -> must NOT inherit User B's local_profile)
      await profileService.clearAll();
      activeUid = 'user-c';
      activeEmail = 'c@example.com';

      expect(await profileService.hasProfile(), isFalse);
      final userCProfile = await profileService.current();
      expect(userCProfile.hasPersonalData, isFalse);

      final scanC = await ApiService.analyzeIngredients(
        ingredients: 'Sugar, skimmed milk powder',
        productName: 'Sweet Milk Snack',
      );
      expect(scanC.analysis!.hasPersonalData, isFalse);
      expect(scanC.analysis!.warnings, isEmpty);
    });

    test('4. Logged in offline (airplane mode): falls back to local_profile or empty profile and scans still complete', () async {
      String? activeUid = 'user-offline';
      bool isOffline = false;

      profileService.configureForTesting(
        uidProvider: () => activeUid,
        emailProvider: () => 'offline@example.com',
        remoteFetch: (uid) async {
          if (isOffline) {
            throw TimeoutException('Network unreachable (airplane mode)');
          }
          return {
            'id': uid,
            'name': 'Offline User',
            'health_conditions': ['diabetes'],
            'allergies': ['milk'],
          };
        },
      );

      // Step A: Online fetch populates 'local_profile'
      final onlineProfile = await profileService.current();
      expect(onlineProfile.name, 'Offline User');

      // Step B: Simulate cold restart while in airplane mode
      profileService.clearCache();
      isOffline = true;

      // current() never throws and restores from 'local_profile'
      final offlineProfile = await profileService.current();
      expect(offlineProfile.name, 'Offline User');
      expect(offlineProfile.healthConditions, ['diabetes']);
      expect(offlineProfile.allergies, ['milk']);
      expect(await profileService.hasProfile(), isTrue);

      final offlineScan = await ApiService.analyzeIngredients(
        ingredients: 'Sugar, skimmed milk powder',
        productName: 'Sweet Milk Snack',
      );
      expect(offlineScan.analysis!.hasPersonalData, isTrue);
      expect(offlineScan.analysis!.warnings, hasLength(2));

      // Step C: Offline with NO local_profile cached -> still never throws & completes scan
      await profileService.clearAll();
      final emptyFallback = await profileService.current();
      expect(emptyFallback.hasPersonalData, isFalse);

      final fallbackResult = await AnalysisService().analyzeCurrent(
        ingredientsText: 'Sugar, skimmed milk powder',
        productName: 'Sweet Milk Snack',
      );
      expect(fallbackResult.hasPersonalData, isFalse);
      expect(fallbackResult.warnings, isEmpty);
    });
  });

  group('ProductResultScreen personal verdict vs banner', () {
    testWidgets('shows setup banner and hides personal verdict when hasPersonalData is false', (tester) async {
      profileService.configureForTesting(uidProvider: () => null);

      final product = await ApiService.analyzeIngredients(
        ingredients: 'Wheat flour, sugar, skimmed milk powder',
        productName: 'Milk Biscuit',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ProductResultScreen(product: product),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Add conditions or allergies for a personal verdict'),
        findsOneWidget,
      );
      expect(find.text('General'), findsOneWidget);
      expect(find.text('Personal Verdict'), findsNothing);
    });

    testWidgets('shows personal verdict and reasons when hasPersonalData is true', (tester) async {
      profileService.configureForTesting(uidProvider: () => null);
      await profileService.saveProfile(
        UserProfileModel(name: 'Guest', allergies: ['milk']),
      );

      final product = await ApiService.analyzeIngredients(
        ingredients: 'Wheat flour, sugar, skimmed milk powder',
        productName: 'Milk Biscuit',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ProductResultScreen(product: product),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Add conditions or allergies for a personal verdict'),
        findsNothing,
      );
      expect(find.text('Personal Verdict'), findsOneWidget);
      expect(find.text('Avoid'), findsOneWidget);
      expect(
        find.textContaining('Skimmed Milk Powder'),
        findsWidgets,
      );
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:kyb_app/models/product_model.dart';
import 'package:kyb_app/models/verdict.dart';
import 'package:kyb_app/screens/home/home_screen.dart';
import 'package:kyb_app/screens/profile/profile_screen.dart';
import 'package:kyb_app/services/history_service.dart';

ProductModel _makeProduct({
  required String id,
  required String name,
  required int rating,
  required Verdict verdict,
  required List<String> cons,
}) {
  return ProductModel(
    id: id,
    name: name,
    brand: 'TestBrand',
    ingredients: 'potatoes, palm oil, salt',
    rating: rating,
    pros: const [],
    cons: cons,
    allergens: const [],
    isVeg: true,
    healthSummary: 'Test summary',
    recommendation: verdict.label,
    verdict: verdict,
    personalAdvice: 'Test advice',
    scannedAt: DateTime.now(),
  );
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'test-anon-key',
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await HistoryService.clearHistory();
  });

  testWidgets(
      'HomeScreen empty state shows Scan your first product and Try a meal estimate',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Scan your first product'), findsOneWidget);
    expect(find.text('Your profile'), findsOneWidget);
    expect(find.text('Try a meal estimate'), findsOneWidget);
  });

  testWidgets('HomeScreen populated state shows weekly score, chips, and insight',
      (WidgetTester tester) async {
    await HistoryService.addScan(
      _makeProduct(
        id: '1',
        name: 'Salted Chips',
        rating: 2,
        verdict: Verdict.avoid,
        cons: const ['High sodium', 'Palm oil'],
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('40'), findsWidgets);
    expect(find.text('Avoid'), findsWidgets);
    expect(find.text('Insight of the day'), findsOneWidget);
    expect(find.text('Salted Chips'), findsOneWidget);
  });

  testWidgets('ProfileScreen Clear history empties HistoryService',
      (WidgetTester tester) async {
    await HistoryService.addScan(
      _makeProduct(
        id: '2',
        name: 'Oats',
        rating: 4,
        verdict: Verdict.safe,
        cons: const [],
      ),
    );
    expect((await HistoryService.getHistory()).length, 1);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final clearBtn = find.text('Clear history');
    await tester.ensureVisible(clearBtn);
    await tester.tap(clearBtn);
    await tester.pumpAndSettle();

    expect(await HistoryService.getHistory(), isEmpty);
    expect(find.text('Scan history cleared'), findsOneWidget);
  });
}

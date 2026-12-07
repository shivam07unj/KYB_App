import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/product_model.dart';

class HistoryService {
  static const String _historyKey = 'scan_history';

  static Future<List<ProductModel>> getHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final historyJson = prefs.getStringList(_historyKey) ?? [];
    bool needsMigration = false;
    final items = <ProductModel>[];

    for (final raw in historyJson) {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final rec = (decoded['recommendation'] as String? ?? '').toUpperCase();
      if (decoded['verdict'] == null ||
          rec == 'EAT' ||
          rec == 'MODERATE' ||
          rec == 'LIMIT') {
        needsMigration = true;
      }
      items.add(ProductModel.fromJson(decoded));
    }

    items.sort((a, b) => b.scannedAt.compareTo(a.scannedAt));

    if (needsMigration) {
      await prefs.setStringList(
        _historyKey,
        items.map((p) => jsonEncode(p.toJson())).toList(),
      );
    }

    return items;
  }

  static Future<void> addScan(ProductModel product) async {
    final prefs = await SharedPreferences.getInstance();
    final historyJson = prefs.getStringList(_historyKey) ?? [];
    historyJson.insert(0, jsonEncode(product.toJson()));
    // Keep max 50 items
    if (historyJson.length > 50) {
      historyJson.removeRange(50, historyJson.length);
    }
    await prefs.setStringList(_historyKey, historyJson);
  }

  static Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }

  static Future<void> removeScan(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final historyJson = prefs.getStringList(_historyKey) ?? [];
    historyJson.removeWhere((item) {
      final data = jsonDecode(item);
      return data['id'] == id;
    });
    await prefs.setStringList(_historyKey, historyJson);
  }
}

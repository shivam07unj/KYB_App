import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/search_result_model.dart';

/// OFFProduct
/// ──────────
/// Parsed wrapper around an OpenFoodFacts API product response.

class OFFProduct {
  final String name;
  final String brand;
  final String? imageUrl;
  final String ingredientsText;
  final Map<String, dynamic> nutriments;

  const OFFProduct({
    required this.name,
    required this.brand,
    this.imageUrl,
    required this.ingredientsText,
    required this.nutriments,
  });
}

/// Thrown when the requested barcode is not found in OpenFoodFacts.
class ProductNotFoundException implements Exception {
  final String barcode;
  ProductNotFoundException(this.barcode);

  @override
  String toString() => 'ProductNotFoundException: barcode $barcode not found '
      'in OpenFoodFacts database.';
}

/// OpenFoodFactsService
/// ─────────────────────
/// Fetches product data from the free OpenFoodFacts API.
/// No API key required.
///
/// Endpoint: GET https://world.openfoodfacts.org/api/v0/product/{barcode}.json
/// Timeout:  8 seconds
///
/// Throws [ProductNotFoundException] if status != 1 in the response.
/// Null-safe parsing — every optional field defaults gracefully.

class OpenFoodFactsService {
  static const _baseUrl = 'https://world.openfoodfacts.org/api/v0/product';
  static const _timeout = Duration(seconds: 8);
  static const _userAgent = 'KnowYourBite/1.0 (hackathon; contact via GitHub)';

  final http.Client _client;

  /// Optionally inject a custom [http.Client] for testing.
  OpenFoodFactsService({http.Client? client})
      : _client = client ?? http.Client();

  /// Fetches [barcode] from OpenFoodFacts.
  ///
  /// Throws [ProductNotFoundException] when the product is missing.
  /// Throws a generic [Exception] on network/timeout errors.
  Future<OFFProduct> fetchByBarcode(String barcode) async {
    final uri = Uri.parse('$_baseUrl/${barcode.trim()}.json');

    late final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'User-Agent': _userAgent})
          .timeout(_timeout);
    } catch (e) {
      throw Exception('OpenFoodFacts request failed: $e');
    }

    if (response.statusCode != 200) {
      throw Exception(
          'OpenFoodFacts returned HTTP ${response.statusCode} for barcode $barcode.');
    }

    final Map<String, dynamic> body;
    try {
      body = json.decode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('OpenFoodFacts returned malformed JSON for barcode $barcode.');
    }

    final status = body['status'] as int? ?? 0;
    if (status != 1) {
      throw ProductNotFoundException(barcode);
    }

    final product = body['product'] as Map<String, dynamic>? ?? {};

    return OFFProduct(
      name: _str(product['product_name']) ??
          _str(product['product_name_en']) ??
          '',
      brand: _str(product['brands']) ?? '',
      imageUrl: _str(product['image_front_url']) ??
          _str(product['image_url']),
      ingredientsText: _str(product['ingredients_text']) ??
          _str(product['ingredients_text_en']) ??
          '',
      nutriments: Map<String, dynamic>.from(
          product['nutriments'] as Map? ?? {}),
    );
  }

  /// Searches OpenFoodFacts for [query].
  ///
  /// Returns up to 8 [SearchResultModel] results.
  /// Gracefully returns an empty list on errors or timeouts to prevent UI crashes.
  Future<List<SearchResultModel>> searchProducts(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    // Attempt 1: Precise search
    List<SearchResultModel> results = await _executeSearch(trimmed);
    
    // Attempt 2: Fuzzy Fallback (if no results and original had special chars)
    if (results.isEmpty && trimmed.contains(RegExp(r'[^a-zA-Z0-9 ]'))) {
      final flattened = trimmed.replaceAll(RegExp(r'[^a-zA-Z0-9 ]'), ' ').replaceAll(RegExp(r'\s+'), ' ');
      if (flattened != trimmed) {
        results = await _executeSearch(flattened);
      }
    }

    return results;
  }

  Future<List<SearchResultModel>> _executeSearch(String query) async {
    final uri = Uri.parse('https://world.openfoodfacts.org/cgi/search.pl').replace(
      queryParameters: {
        'search_terms': query,
        'search_simple': '1',
        'action': 'process',
        'json': '1',
        'page_size': '24',
      },
    );

    try {
      final response = await _client
          .get(uri, headers: {'User-Agent': _userAgent})
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final body = json.decode(response.body) as Map<String, dynamic>;
        final products = body['products'] as List<dynamic>? ?? [];
        return products
            .map((p) => SearchResultModel.fromJson(p as Map<String, dynamic>))
            .where((p) => p.code.isNotEmpty && p.productName != 'Unknown Product')
            .take(8)
            .toList();
      }
    } catch (_) {
      // Quietly return empty on network/json errors
    }
    return [];
  }

  // ── Helpers ───────────────────────────────────────────────────

  String? _str(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }
}

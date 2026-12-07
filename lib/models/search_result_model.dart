class SearchResultModel {
  final String code;
  final String productName;
  final String brands;
  final String imageUrl;
  final String ingredientsTextEn;
  final String lang;
  final List<String> countriesTags;
  final List<String> allergensTags;

  SearchResultModel({
    required this.code,
    required this.productName,
    required this.brands,
    required this.imageUrl,
    this.ingredientsTextEn = '',
    this.lang = '',
    this.countriesTags = const [],
    this.allergensTags = const [],
  });

  /// A search result is usable only if it has a non-empty English name
  /// (at least 3 characters, dropping blank or "3" / "ab" noise) and
  /// non-empty `ingredients_text_en`.
  bool get isUsable =>
      code.trim().isNotEmpty &&
      productName.trim().length >= 3 &&
      ingredientsTextEn.trim().isNotEmpty;

  factory SearchResultModel.fromJson(Map<String, dynamic> json) {
    final lang = (json['lang']?.toString() ?? '').trim().toLowerCase();
    final nameEn = (json['product_name_en']?.toString() ?? '').trim();
    final rawName = (json['product_name']?.toString() ?? '').trim();

    // Prefer product_name_en; fall back to product_name only if lang is English
    final resolvedName =
        nameEn.isNotEmpty ? nameEn : (lang == 'en' ? rawName : '');

    final ingredientsEn =
        (json['ingredients_text_en']?.toString() ?? '').trim();

    return SearchResultModel(
      code: json['code']?.toString().trim() ?? '',
      productName: resolvedName,
      brands: (json['brands']?.toString() ?? '').trim(),
      imageUrl: (json['image_front_small_url']?.toString() ??
              json['image_url']?.toString() ??
              '')
          .trim(),
      ingredientsTextEn: ingredientsEn,
      lang: lang,
      countriesTags: (json['countries_tags'] as List? ?? [])
          .map((e) => e?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .toList(),
      allergensTags: (json['allergens_tags'] as List? ?? [])
          .map((e) => e?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'product_name': productName,
        'brands': brands,
        'image_front_small_url': imageUrl,
        'ingredients_text_en': ingredientsTextEn,
        'lang': lang,
        'countries_tags': countriesTags,
        'allergens_tags': allergensTags,
      };
}

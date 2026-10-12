class SearchResultModel {
  final String code;
  final String productName;
  final String brands;
  final String imageUrl;

  SearchResultModel({
    required this.code,
    required this.productName,
    required this.brands,
    required this.imageUrl,
  });

  factory SearchResultModel.fromJson(Map<String, dynamic> json) {
    return SearchResultModel(
      code: json['code']?.toString() ?? '',
      productName: json['product_name'] ?? json['product_name_en'] ?? 'Unknown Product',
      brands: json['brands'] ?? 'Unknown Brand',
      imageUrl: json['image_url'] ?? json['image_front_small_url'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'product_name': productName,
        'brands': brands,
        'image_url': imageUrl,
      };
}

import 'analysis_result.dart';

class ProductModel {
  final String id;
  final String name;
  final String brand;
  final String imageUrl;
  final String ingredients;
  final int rating;
  final List<String> pros;
  final List<String> cons;
  final List<String> allergens;
  final bool isVeg;
  final String healthSummary;
  final String recommendation;
  final String personalAdvice;
  final DateTime scannedAt;
  final AnalysisResult? analysis;

  ProductModel({
    required this.id,
    required this.name,
    required this.brand,
    this.imageUrl = '',
    required this.ingredients,
    required this.rating,
    required this.pros,
    required this.cons,
    required this.allergens,
    required this.isVeg,
    required this.healthSummary,
    required this.recommendation,
    required this.personalAdvice,
    this.analysis,
    DateTime? scannedAt,
  }) : scannedAt = scannedAt ?? DateTime.now();

  int get healthScore => analysis?.healthScore ?? (rating * 20).clamp(0, 100);

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: json['name'] ?? json['productName'] ?? 'Unknown Product',
      brand: json['brand'] ?? 'Unknown Brand',
      imageUrl: json['imageUrl'] ?? '',
      ingredients: json['ingredients'] ?? '',
      rating: json['rating'] ?? 3,
      pros: List<String>.from(json['pros'] ?? []),
      cons: List<String>.from(json['cons'] ?? []),
      allergens: List<String>.from(json['allergens'] ?? []),
      isVeg: json['isVeg'] ?? true,
      healthSummary: json['healthSummary'] ?? '',
      recommendation: json['recommendation'] ?? 'MODERATE',
      personalAdvice: json['personalAdvice'] ?? '',
      analysis: json['analysis'] != null
          ? AnalysisResult.fromJson(json['analysis'])
          : null,
      scannedAt: json['scannedAt'] != null
          ? DateTime.parse(json['scannedAt'])
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'brand': brand,
        'imageUrl': imageUrl,
        'ingredients': ingredients,
        'rating': rating,
        'pros': pros,
        'cons': cons,
        'allergens': allergens,
        'isVeg': isVeg,
        'healthSummary': healthSummary,
        'recommendation': recommendation,
        'personalAdvice': personalAdvice,
        'analysis': analysis?.toJson(),
        'scannedAt': scannedAt.toIso8601String(),
      };

  static List<ProductModel> mockHistory = [
    ProductModel(
      id: '1',
      name: 'Maggi 2-Minute Noodles',
      brand: 'Nestlé',
      ingredients: 'Wheat flour, palm oil, salt, sugar, spices, MSG',
      rating: 2,
      pros: ['Quick meal option', 'Contains wheat protein'],
      cons: ['High sodium', 'Contains MSG', 'Trans fats from palm oil'],
      allergens: ['Gluten', 'Soy'],
      isVeg: true,
      healthSummary: 'Processed instant noodles with high sodium and MSG content.',
      recommendation: 'MODERATE',
      personalAdvice: 'Limit to once a week. Add vegetables for better nutrition.',
      scannedAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
    ProductModel(
      id: '2',
      name: 'Amul Dark Chocolate',
      brand: 'Amul',
      ingredients: 'Cocoa solids, sugar, cocoa butter, milk solids, emulsifier',
      rating: 4,
      pros: ['Rich in antioxidants', 'Good cocoa content', 'Moderate sugar'],
      cons: ['Contains milk allergen'],
      allergens: ['Milk', 'Soy'],
      isVeg: true,
      healthSummary: 'Dark chocolate with good cocoa content and moderate sugar levels.',
      recommendation: 'EAT',
      personalAdvice: '1–2 squares daily is heart-healthy. Great for mood boost!',
      scannedAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    ProductModel(
      id: '3',
      name: 'Coca-Cola Classic',
      brand: 'Coca-Cola',
      ingredients: 'Carbonated water, sugar, caramel color, phosphoric acid, caffeine',
      rating: 1,
      pros: ['Refreshing taste'],
      cons: ['Very high sugar', 'No nutritional value', 'Acidic on teeth'],
      allergens: [],
      isVeg: true,
      healthSummary: 'High-sugar carbonated beverage with no nutritional benefits.',
      recommendation: 'AVOID',
      personalAdvice: 'Switch to sparkling water with lime for a healthier alternative.',
      scannedAt: DateTime.now().subtract(const Duration(days: 3)),
    ),
  ];
}

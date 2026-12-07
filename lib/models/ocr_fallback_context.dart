import 'analysis_result.dart';

/// Carries partial product info (e.g. Open Food Facts nutrition/brand/name)
/// into [OcrScannerScreen] when ingredients were missing or too short so OCR
/// ingredients can be merged with existing OFF nutriments.
class OcrFallbackContext {
  final String? barcode;
  final String productName;
  final String brand;
  final String? imageUrl;
  final Map<String, dynamic>? nutriments;
  final OffCrossCheck? offData;

  const OcrFallbackContext({
    this.barcode,
    this.productName = '',
    this.brand = '',
    this.imageUrl,
    this.nutriments,
    this.offData,
  });

  bool get hasOffNutriments => nutriments != null && nutriments!.isNotEmpty;
}

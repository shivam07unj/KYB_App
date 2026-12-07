import 'package:flutter/material.dart';
import '../../models/ocr_fallback_context.dart';
import '../../theme/app_theme.dart';

/// Shared bottom sheet shown whenever a barcode is not found in Open Food Facts
/// or a found OFF product has missing/short (<10 char) `ingredientsText`.
///
/// Offers one-tap fallback to `/ocr` while carrying any available OFF metadata
/// (`nutriments`, `productName`, `brand`, `imageUrl`, `offData`) in
/// [OcrFallbackContext].
Future<T?> showMissingIngredientsOcrSheet<T>(
  BuildContext context, {
  required String barcode,
  OcrFallbackContext? fallbackContext,
  bool replaceCurrentRouteOnOcr = false,
  VoidCallback? onEnterBarcodeManually,
  VoidCallback? onTryAnother,
  VoidCallback? onClosedWithoutAction,
}) {
  final hasOffNutrition = fallbackContext?.hasOffNutriments ?? false;
  final productLabel = (fallbackContext?.productName.isNotEmpty ?? false)
      ? fallbackContext!.productName
      : barcode;

  final String bodyText;
  if (hasOffNutrition) {
    bodyText =
        'We found nutrition data for "$productLabel", but its ingredient list is missing or incomplete. Scan the label photo so we can merge the ingredients with the nutrition facts.';
  } else if (fallbackContext != null) {
    bodyText =
        'We found "$productLabel" in Open Food Facts, but the ingredients list is missing or too short. Scan the product label directly instead!';
  } else {
    bodyText =
        "We couldn't find barcode $barcode in Open Food Facts. You can still scan the ingredients label directly!";
  }

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                color: (hasOffNutrition ? AppColors.warning : AppColors.error)
                    .withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasOffNutrition
                    ? Icons.document_scanner_rounded
                    : Icons.search_off_rounded,
                color: hasOffNutrition ? AppColors.warning : AppColors.error,
                size: 40,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const Text(
              'Ingredients not found. Scan the label?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.base),
            Text(
              bodyText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  final args = fallbackContext ??
                      OcrFallbackContext(barcode: barcode);
                  if (replaceCurrentRouteOnOcr) {
                    Navigator.of(context)
                        .pushReplacementNamed('/ocr', arguments: args);
                  } else {
                    Navigator.of(context).pushNamed('/ocr', arguments: args);
                  }
                },
                icon: const Icon(Icons.document_scanner, color: Colors.white),
                label: const Text(
                  'Scan the label',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                ),
              ),
            ),
            if (onEnterBarcodeManually != null) ...[
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onEnterBarcodeManually();
                  },
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text(
                    'Enter barcode manually',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  onTryAnother?.call();
                },
                child: Text(
                  onTryAnother != null ? 'Try another product' : 'Dismiss',
                  style: const TextStyle(color: AppColors.textHint),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  ).then((val) {
    onClosedWithoutAction?.call();
    return val;
  });
}

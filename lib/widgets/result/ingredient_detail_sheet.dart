import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../models/ingredient_model.dart';
import '../../../models/analysis_result.dart';
import '../../engine/allergen_detector.dart';

class IngredientDetailSheet {
  static void show(BuildContext context, IngredientModel ingredient, AnalysisResult analysisResult) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.8,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (ctx, scrollController) {
          return Container(
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(
                    controller: scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                ingredient.name.toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                                border: Border.all(color: AppColors.primary.withOpacity(0.3)),
                              ),
                              child: Text(
                                ingredient.type,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        _buildRiskBanner(ingredient),
                        const SizedBox(height: AppSpacing.xl),

                        // Allergen Warning
                        if (analysisResult.allergens.isNotEmpty)
                          _buildAllergenWarning(ingredient, analysisResult.allergens),

                        _buildSectionHeader(Icons.help_outline_rounded, 'What is this?'),
                        const SizedBox(height: 8),
                        Text(
                          ingredient.shortDesc,
                          style: const TextStyle(
                            fontSize: 15,
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        const Divider(color: AppColors.divider),
                        const SizedBox(height: AppSpacing.lg),

                        _buildSectionHeader(Icons.science_outlined, 'Detailed Explanation'),
                        const SizedBox(height: 8),
                        Text(
                          ingredient.detailedDesc,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                            height: 1.5,
                          ),
                        ),

                        if (ingredient.effects.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xl),
                          _buildSectionHeader(Icons.medical_information_outlined, 'Reported Effects'),
                          const SizedBox(height: 8),
                          ...ingredient.effects.map((e) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('• ', style: TextStyle(color: AppColors.textSecondary, fontSize: 16)),
                                    Expanded(
                                      child: Text(
                                        e,
                                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                                      ),
                                    ),
                                  ],
                                ),
                              )),
                        ],

                        const SizedBox(height: AppSpacing.xl),
                        _buildSectionHeader(Icons.source_outlined, 'Data Sources'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: ingredient.source.map((src) {
                            return Chip(
                              label: Text(src, style: const TextStyle(fontSize: 12, color: AppColors.textPrimary)),
                              backgroundColor: AppColors.card,
                              side: const BorderSide(color: AppColors.divider),
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                            );
                          }).toList(),
                        ),

                        const SizedBox(height: AppSpacing.xl),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            border: Border.all(color: AppColors.divider),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.verified_user_outlined, size: 20, color: AppColors.primary),
                              const SizedBox(width: 8),
                              const Text('Confidence Level:', style: TextStyle(color: AppColors.textSecondary)),
                              const Spacer(),
                              Text(
                                ingredient.confidence,
                                style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static Widget _buildRiskBanner(IngredientModel ingredient) {
    Color color;
    IconData icon;
    String label;

    switch (ingredient.risk) {
      case RiskLevel.avoid:
        color = AppColors.error;
        icon = Icons.cancel_rounded;
        label = 'Avoid';
        break;
      case RiskLevel.caution:
        color = AppColors.warning;
        icon = Icons.warning_rounded;
        label = 'Caution';
        break;
      case RiskLevel.safe:
      default:
        color = AppColors.success;
        icon = Icons.check_circle_rounded;
        label = 'Safe';
        break;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Text(
            '$label Ingredient',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildAllergenWarning(IngredientModel ingredient, List<String> detectedAllergens) {
    // Check if THIS ingredient caused the allergen warning
    bool isAllergen = false;
    final det = AllergenDetector();
    final thisIngDetected = det.detect([ingredient], 'NO_TEXT'); // passing NO_TEXT to avoid false positive from other things
    
    // Check if the detection actually overlaps with detected allergens
    for (final a in thisIngDetected) {
      if (detectedAllergens.contains(a)) {
        isAllergen = true;
        break;
      }
    }

    if (!isAllergen) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.error.withOpacity(0.1),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: AppColors.error.withOpacity(0.3)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'This ingredient belongs to a detected allergen group (${thisIngDetected.join(', ')}).',
                style: const TextStyle(
                  color: AppColors.error,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _buildSectionHeader(IconData icon, String title) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.textSecondary),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

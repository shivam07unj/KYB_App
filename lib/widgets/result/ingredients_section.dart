import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../models/ingredient_model.dart';
import '../../../models/analysis_result.dart';
import 'ingredient_detail_sheet.dart';

class IngredientsSection extends StatelessWidget {
  final AnalysisResult analysisResult;

  const IngredientsSection({super.key, required this.analysisResult});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Ingredients',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Ingredients analysed: ${analysisResult.ingredients.length} of ${analysisResult.ingredients.length + analysisResult.unknownIngredients.length}',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.textHint,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        
        // ── PART A: Raw Wrap ──
        _buildRawList(),
        const SizedBox(height: AppSpacing.xl),

        // ── PART B: Analyzed Groups ──
        if (analysisResult.ingredients.isNotEmpty) ...[
          const Text(
            'Ingredients we analyzed',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Tap any to learn more',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.textHint,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _buildGroupedMatches(context),
        ],

        // ── PART C: Unidentified ──
        if (analysisResult.unknownIngredients.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Unknown ingredients (${analysisResult.unknownIngredients.length})',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          ...analysisResult.unknownIngredients.map((unknown) {
            final offNote = analysisResult.offData?.noteForToken(unknown);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• $unknown',
                    style: TextStyle(
                      fontSize: 14,
                      fontStyle: FontStyle.italic,
                      color: AppColors.textSecondary.withValues(alpha: 0.9),
                    ),
                  ),
                  if (offNote != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 14, top: 2),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'OFF data',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              offNote.note,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          }),
          const SizedBox(height: 4),
          const Text(
            'Ingredients not matched in our local database are listed above.',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textHint,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRawList() {
    final List<Widget> chips = [];

    // Matched chips
    for (final ing in analysisResult.ingredients) {
      Color borderColor;
      switch (ing.risk) {
        case RiskLevel.avoid:
          borderColor = AppColors.error;
          break;
        case RiskLevel.caution:
          borderColor = AppColors.warning;
          break;
        case RiskLevel.safe:
        default:
          borderColor = AppColors.success;
          break;
      }

      chips.add(Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(AppRadius.full),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: Text(
          ing.name,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ));
    }

    // Unmatched chips
    for (final unknown in analysisResult.unknownIngredients) {
      chips.add(Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.divider.withOpacity(0.3),
          borderRadius: BorderRadius.circular(AppRadius.full),
          border: Border.all(color: AppColors.divider),
        ),
        child: Text(
          unknown,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: AppColors.textSecondary,
          ),
        ),
      ));
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: chips,
    );
  }

  Widget _buildGroupedMatches(BuildContext context) {
    // Group by ingredient.type
    final Map<String, List<IngredientModel>> groups = {};
    for (final ing in analysisResult.ingredients) {
      final t = ing.type.isNotEmpty ? ing.type : 'Other';
      if (!groups.containsKey(t)) groups[t] = [];
      groups[t]!.add(ing);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: groups.entries.map((entry) {
        final type = entry.key;
        final list = entry.value;

        return Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.border),
            boxShadow: AppShadows.soft,
          ),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
              iconColor: AppColors.textSecondary,
              collapsedIconColor: AppColors.textHint,
              title: Text(
                '$type (${list.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              children: list.map((ing) {
                return _buildClickableIngredientRow(context, ing);
              }).toList(),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildClickableIngredientRow(BuildContext context, IngredientModel ing) {
    Color riskColor;
    String riskLabel;

    switch (ing.risk) {
      case RiskLevel.avoid:
        riskColor = AppColors.error;
        riskLabel = 'AVOID';
        break;
      case RiskLevel.caution:
        riskColor = AppColors.warning;
        riskLabel = 'CAUTION';
        break;
      case RiskLevel.safe:
      default:
        riskColor = AppColors.success;
        riskLabel = 'SAFE';
        break;
    }

    return InkWell(
      onTap: () => IngredientDetailSheet.show(context, ing, analysisResult),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: riskColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                ing.name,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: riskColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: riskColor.withOpacity(0.3)),
              ),
              child: Text(
                riskLabel,
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: riskColor),
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textHint),
          ],
        ),
      ),
    );
  }
}

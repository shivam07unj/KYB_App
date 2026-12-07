import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../models/nutrition_flag.dart';

class NutritionSection extends StatelessWidget {
  final List<NutritionFlag> flags;

  const NutritionSection({super.key, required this.flags});

  @override
  Widget build(BuildContext context) {
    if (flags.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(AppRadius.base),
          border: Border.all(color: AppColors.divider),
        ),
        child: Column(
          children: [
            Icon(Icons.monitor_weight_outlined, size: 40, color: AppColors.textHint.withOpacity(0.5)),
            const SizedBox(height: 12),
            const Text(
              'Nutrition values not available for this scan',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: AppColors.textHint,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Nutrition per 100g',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: AppSpacing.md,
            crossAxisSpacing: AppSpacing.md,
            childAspectRatio: 1.1,
          ),
          itemCount: flags.length,
          itemBuilder: (context, index) {
            final flag = flags[index];
            return _NutritionCard(flag: flag);
          },
        ),
      ],
    );
  }
}

class _NutritionCard extends StatelessWidget {
  final NutritionFlag flag;

  const _NutritionCard({required this.flag});

  IconData _getIconData(String label) {
    switch (label.toLowerCase()) {
      case 'sugar':
        return Icons.cookie_rounded;
      case 'salt':
        return Icons.invert_colors_rounded;
      case 'total fat':
        return Icons.opacity_rounded;
      case 'saturated fat':
        return Icons.water_drop_rounded;
      default:
        return Icons.monitor_weight_outlined;
    }
  }

  Color _getSeverityColor(NutritionSeverity severity) {
    switch (severity) {
      case NutritionSeverity.red:
        return AppColors.error;
      case NutritionSeverity.yellow:
        return AppColors.warning;
      case NutritionSeverity.green:
        return AppColors.success;
    }
  }

  String _getSeverityLabel(NutritionSeverity severity) {
    switch (severity) {
      case NutritionSeverity.red:
        return 'High';
      case NutritionSeverity.yellow:
        return 'Moderate';
      case NutritionSeverity.green:
        return 'Low';
    }
  }

  double _getFillPercentage(NutritionSeverity severity) {
    switch (severity) {
      case NutritionSeverity.red:
        return 1.0;
      case NutritionSeverity.yellow:
        return 0.5;
      case NutritionSeverity.green:
        return 0.2;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _getSeverityColor(flag.severity);
    final severityLabel = _getSeverityLabel(flag.severity);
    final fillPct = _getFillPercentage(flag.severity);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.base),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(_getIconData(flag.label), size: 18, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  flag.label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const Spacer(),
          Text(
            '${flag.value.toStringAsFixed(1)} ${flag.unit}',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          // Progress bar
          Stack(
            children: [
              Container(
                height: 4,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  return Container(
                    height: 4,
                    width: constraints.maxWidth * fillPct,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            severityLabel,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';

class NutriScoreWidget extends StatelessWidget {
  final String score;
  final String? sourceNote;

  const NutriScoreWidget({
    super.key,
    required this.score,
    this.sourceNote,
  });

  static const _colors = {
    'A': Color(0xFF038141),
    'B': Color(0xFF85BB2F),
    'C': Color(0xFFFECB02),
    'D': Color(0xFFEE8100),
    'E': Color(0xFFE63E11),
  };

  static const _descriptions = {
    'A': 'Very good nutritional quality',
    'B': 'Good nutritional quality',
    'C': 'Average nutritional quality',
    'D': 'Poor nutritional quality',
    'E': 'Very poor nutritional quality',
  };

  @override
  Widget build(BuildContext context) {
    final activeGrade = score.toUpperCase();
    final grades = ['A', 'B', 'C', 'D', 'E'];
    final description = _descriptions[activeGrade] ?? 'Unknown nutritional quality';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.base),
        boxShadow: AppShadows.soft,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Nutri-Score',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              if (sourceNote != null && sourceNote!.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  '($sourceNote)',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: grades.map((grade) {
              final isActive = grade == activeGrade;
              return Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: isActive ? 48 : 36,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: isActive
                        ? _colors[grade]
                        : _colors[grade]!.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    boxShadow: isActive
                        ? [
                            BoxShadow(
                              color: _colors[grade]!.withOpacity(0.4),
                              blurRadius: 8,
                              offset: const Offset(0, 4),
                            )
                          ]
                        : null,
                  ),
                  child: Center(
                    child: Text(
                      grade,
                      style: TextStyle(
                        fontSize: isActive ? 24 : 16,
                        fontWeight: FontWeight.w900,
                        color: isActive
                            ? Colors.white
                            : _colors[grade]!.withOpacity(0.8),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: AppColors.textSecondary.withOpacity(0.7),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  description,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

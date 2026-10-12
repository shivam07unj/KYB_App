import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../theme/app_theme.dart';
import 'glass_container.dart';

class ShimmerCard extends StatelessWidget {
  final bool compact;

  const ShimmerCard({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Container(
        width: 170,
        margin: const EdgeInsets.only(right: 14),
        child: GlassContainer(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 100,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.textHint.withOpacity(0.1),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppRadius.base),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(height: 14, width: 100, color: AppColors.textHint.withOpacity(0.1)),
                    const SizedBox(height: 8),
                    Container(height: 12, width: 60, color: AppColors.textHint.withOpacity(0.1)),
                    const SizedBox(height: 14),
                    Container(
                      height: 20,
                      width: 50,
                      decoration: BoxDecoration(
                        color: AppColors.textHint.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(AppRadius.full),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ).animate(onPlay: (controller) => controller.repeat()).shimmer(duration: const Duration(milliseconds: 1200), color: Colors.white12);
    }

    // Full layout
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: GlassContainer(
        padding: const EdgeInsets.all(AppSpacing.base),
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: AppColors.textHint.withOpacity(0.1),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(height: 16, width: 140, color: AppColors.textHint.withOpacity(0.1)),
                  const SizedBox(height: 8),
                  Container(height: 14, width: 80, color: AppColors.textHint.withOpacity(0.1)),
                  const SizedBox(height: 12),
                  Container(
                    height: 20,
                    width: 60,
                    decoration: BoxDecoration(
                      color: AppColors.textHint.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(AppRadius.full),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: AppColors.textHint.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    ).animate(onPlay: (controller) => controller.repeat()).shimmer(duration: const Duration(milliseconds: 1200), color: Colors.white12);
  }
}

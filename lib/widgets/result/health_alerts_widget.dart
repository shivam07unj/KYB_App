import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../models/product_model.dart';
import '../glass_container.dart';

class HealthAlertsWidget extends StatelessWidget {
  final ProductModel product;

  const HealthAlertsWidget({super.key, required this.product});

  @override
  Widget build(BuildContext context) {
    final cons = product.cons;
    final allergens = product.analysis?.allergens ?? [];

    if (cons.isEmpty && allergens.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.sm, left: 4),
          child: Text(
            'Based on your health profile',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        GlassContainer(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              if (allergens.isNotEmpty)
                ...allergens.map((allergen) => _buildAlertItem(
                      text: 'Contains Allergen: $allergen',
                      icon: Icons.warning_rounded,
                      color: AppColors.error,
                      isLast: cons.isEmpty && allergen == allergens.last,
                    )),
              ...cons.asMap().entries.map((entry) => _buildAlertItem(
                    text: entry.value,
                    icon: Icons.info_outline_rounded,
                    color: AppColors.warning,
                    isLast: entry.key == cons.length - 1,
                  )),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAlertItem({
    required String text,
    required IconData icon,
    required Color color,
    required bool isLast,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        border: isLast ? null : Border(bottom: BorderSide(color: Colors.white.withOpacity(0.05))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: color,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

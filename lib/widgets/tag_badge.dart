import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum BadgeType { subtle, solidMedium, prominent }

class TagBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final Color? textColor;
  final BadgeType type;

  const TagBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.textColor,
    this.type = BadgeType.subtle,
  });

  factory TagBadge.veg() => const TagBadge(
        label: 'Vegetarian',
        color: Color(0xFFE8F5E9),
        textColor: Color(0xFF2E7D32),
        icon: Icons.eco_rounded,
        type: BadgeType.subtle,
      );

  factory TagBadge.nonVeg() => const TagBadge(
        label: 'Non-Veg',
        color: Color(0xFFFFEBEE),
        textColor: Color(0xFFC62828),
        icon: Icons.circle,
        type: BadgeType.subtle,
      );

  factory TagBadge.allergen(String allergen) => TagBadge(
        label: allergen,
        color: AppColors.warning.withOpacity(0.1),
        textColor: AppColors.warning,
        icon: Icons.warning_amber_rounded,
        type: BadgeType.subtle,
      );

  factory TagBadge.nutriScore(String rating) => TagBadge(
        label: 'Nutri $rating',
        color: _nutriScoreColor(rating),
        textColor: Colors.white,
        icon: Icons.star_rounded,
        type: BadgeType.solidMedium,
      );

  factory TagBadge.recommendation(String rec) {
    Color c;
    IconData ic;

    switch (rec.toUpperCase()) {
      case 'SAFE':
        c = AppColors.success;
        ic = Icons.check_circle;
        break;
      case 'CAUTION':
        c = AppColors.warning;
        ic = Icons.warning_rounded;
        break;
      case 'AVOID':
        c = AppColors.error;
        ic = Icons.cancel;
        break;
      default:
        c = AppColors.warning;
        ic = Icons.info;
    }

    return TagBadge(
      label: rec,
      color: c,
      textColor: Colors.white,
      icon: ic,
      type: BadgeType.prominent,
    );
  }

  static Color _nutriScoreColor(String rating) {
    switch (rating.toUpperCase()) {
      case 'A':
        return const Color(0xFF038141);
      case 'B':
        return const Color(0xFF85BB2F);
      case 'C':
        return const Color(0xFFFECB02);
      case 'D':
        return const Color(0xFFEE8100);
      case 'E':
        return const Color(0xFFE63E11);
      default:
        return AppColors.textHint;
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (type) {
      case BadgeType.prominent:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppRadius.full),
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.3),
                blurRadius: 8,
                spreadRadius: 1,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: textColor ?? Colors.white),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: textColor ?? Colors.white,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        );
      case BadgeType.solidMedium:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: textColor ?? Colors.white),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: textColor ?? Colors.white,
                ),
              ),
            ],
          ),
        );
      case BadgeType.subtle:
      default:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: (textColor ?? color).withOpacity(0.15)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 12, color: textColor ?? color),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: textColor ?? color,
                ),
              ),
            ],
          ),
        );
    }
  }
}

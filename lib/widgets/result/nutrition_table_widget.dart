import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../models/nutrition_flag.dart';

class NutritionTableWidget extends StatelessWidget {
  final Map<String, dynamic>? nutriments;
  final List<NutritionFlag> flags;

  const NutritionTableWidget({
    super.key,
    required this.nutriments,
    required this.flags,
  });

  NutritionSeverity _getSeverityFor(String label) {
    for (final flag in flags) {
      if (flag.label.toLowerCase() == label.toLowerCase() ||
          (label.toLowerCase() == 'salt' &&
              flag.nutrientKey == 'sodium_100g')) {
        return flag.severity;
      }
    }
    return NutritionSeverity.green; // Default safe if no flag
  }

  Color _getDotColor(NutritionSeverity severity) {
    switch (severity) {
      case NutritionSeverity.red:
        return AppColors.error;
      case NutritionSeverity.yellow:
        return AppColors.warning;
      case NutritionSeverity.green:
      default:
        return AppColors.success;
    }
  }

  double? _getDouble(String key) {
    if (nutriments == null || !nutriments!.containsKey(key)) return null;
    final val = nutriments![key];
    if (val is num) return val.toDouble();
    if (val is String) return double.tryParse(val);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (nutriments == null || nutriments!.isEmpty) {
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
            Icon(Icons.qr_code_scanner_rounded, size: 40, color: AppColors.textHint.withOpacity(0.5)),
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

    final double rawEnergyKcal = _getDouble('energy-kcal_100g') ?? (_getDouble('energy_100g') != null ? _getDouble('energy_100g')! / 4.184 : 0.0);
    final double? fat = _getDouble('fat_100g');
    final double? satFat = _getDouble('saturated-fat_100g');
    final double? transFat = _getDouble('trans-fat_100g');
    final double? carbs = _getDouble('carbohydrates_100g');
    final double? sugars = _getDouble('sugars_100g');
    final double? fiber = _getDouble('fiber_100g');
    final double? proteins = _getDouble('proteins_100g');
    final double? sodium = _getDouble('sodium_100g');
    final double? salt = sodium != null ? sodium * 2.5 : null;

    if (rawEnergyKcal == 0 && fat == null && carbs == null && proteins == null && salt == null) {
      return const SizedBox.shrink(); // Hide if completely empty mapped values
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.base),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Black top header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Colors.white, // In real labels it's white bg, black text/border
              border: Border(top: BorderSide(width: 6, color: Colors.black)),
              borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.base)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nutrition Facts',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                    letterSpacing: -0.5,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Per 100g / 100ml',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
          ),
          
          _thickDivider(),
          if (rawEnergyKcal > 0) _buildMainRow('Energy', '${rawEnergyKcal.toStringAsFixed(0)} kcal', isBold: true),
          if (rawEnergyKcal > 0) _thickDivider(),
          
          if (fat != null) _buildNutrientRow('Total Fat', fat, null, isBold: true, labelFlag: 'Total Fat'),
          if (satFat != null) _buildNutrientRow('Saturated Fat', satFat, 16, labelFlag: 'Saturated Fat'),
          if (transFat != null) _buildNutrientRow('Trans Fat', transFat, 16),
          if (fat != null || satFat != null || transFat != null) _thickDivider(),
          
          if (carbs != null) _buildNutrientRow('Carbohydrates', carbs, null, isBold: true),
          if (sugars != null) _buildNutrientRow('of which Sugar', sugars, 16, labelFlag: 'Sugar'),
          if (carbs != null || sugars != null) _thickDivider(),
          
          if (fiber != null) _buildNutrientRow('Fiber', fiber, null, isBold: true),
          if (fiber != null) _thinDivider(),
          
          if (proteins != null) _buildNutrientRow('Protein', proteins, null, isBold: true),
          if (proteins != null) _thinDivider(),
          
          if (salt != null) _buildNutrientRow('Salt (from Sodium)', salt, null, isBold: true, labelFlag: 'Salt'),
          if (salt != null) _thickDivider(),

          // Legend
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildLegendItem(AppColors.success, 'Low'),
                _buildLegendItem(AppColors.warning, 'Moderate'),
                _buildLegendItem(AppColors.error, 'High'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainRow(String title, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w500,
              color: Colors.black,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w500,
              color: Colors.black,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNutrientRow(String title, double value, double? indent, {bool isBold = false, String? labelFlag}) {
    // Determine dot based on label if provided
    Widget? dot;
    if (labelFlag != null) {
      final severity = _getSeverityFor(labelFlag);
      dot = Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: _getDotColor(severity),
            shape: BoxShape.circle,
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(left: (indent ?? 16), right: 16, top: 6, bottom: 6),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w400,
              color: Colors.black,
            ),
          ),
          const Spacer(),
          Text(
            '${value.toStringAsFixed(1)}g',
            style: TextStyle(
              fontSize: 15,
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w400,
              color: Colors.black,
            ),
          ),
          if (dot != null) dot,
          if (dot == null && labelFlag == null) const SizedBox(width: 18), // Spacer to align
        ],
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _thickDivider() => Container(height: 4, color: Colors.black);
  Widget _thinDivider() => Container(height: 1, color: Colors.black26);
}

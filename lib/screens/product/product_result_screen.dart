import 'package:flutter/material.dart';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import '../../theme/app_theme.dart';
import '../../widgets/health_score_widget.dart';
import '../../widgets/tag_badge.dart';
import '../../widgets/info_card.dart';
import '../../models/product_model.dart';
import '../../services/history_service.dart';
import '../../widgets/result/nova_score_card.dart';
import '../../widgets/result/nutri_score_widget.dart';
import '../../widgets/result/allergen_banner.dart';
import '../../widgets/result/ingredients_section.dart';
import '../../widgets/result/nutrition_section.dart';
import '../../widgets/result/nutrition_table_widget.dart';
import '../../models/nutrition_flag.dart';

class ProductResultScreen extends StatefulWidget {
  final ProductModel product;

  const ProductResultScreen({super.key, required this.product});

  @override
  State<ProductResultScreen> createState() => _ProductResultScreenState();
}

class _ProductResultScreenState extends State<ProductResultScreen> {
  bool _saved = false;
  bool _saving = false;

  ProductModel get product => widget.product;

  Color get _recommendationColor {
    switch (product.recommendation.toUpperCase()) {
      case 'EAT':
        return AppColors.success;
      case 'AVOID':
        return AppColors.error;
      default:
        return AppColors.warning;
    }
  }

  IconData get _recommendationIcon {
    switch (product.recommendation.toUpperCase()) {
      case 'EAT':
        return Icons.check_circle;
      case 'AVOID':
        return Icons.cancel;
      default:
        return Icons.info;
    }
  }

  Gradient get _headerGradient {
    if (product.healthScore >= 70) {
      return const LinearGradient(
        colors: [Color(0xFF22C55E), Color(0xFF16A34A)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
    }
    if (product.healthScore >= 40) {
      return const LinearGradient(
        colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
    }
    return const LinearGradient(
      colors: [Color(0xFFEF4444), Color(0xFFDC2626)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
  }

  String _generateSummarySentence() {
    if (product.analysis == null) return 'Review the ingredients below for details.';
    final a = product.analysis!;
    if (a.novaScore == 4 && a.healthScore < 50) return 'This is a heavily processed product with concerning additives.';
    if (a.allergens.isNotEmpty) return 'Contains ${a.allergens.join(', ')}. Check if this affects you.';
    final hasRedFlags = a.nutritionFlags.any((f) => f.severity == NutritionSeverity.red);
    final redFlagNames = a.nutritionFlags.where((f) => f.severity == NutritionSeverity.red).map((f) => f.label.toLowerCase()).join(' and ');
    if (hasRedFlags && a.novaScore >= 3) return 'High in $redFlagNames and moderately processed.';
    if (a.healthScore >= 75) return 'Relatively clean ingredient list. ${a.safeCount} safe ingredients found.';
    return 'Mixed profile — review the ingredients below for details.';
  }

  @override

  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          // Header with floating buttons
          SliverAppBar(
            expandedHeight: 240,
            pinned: true,
            backgroundColor: AppColors.primary,
            automaticallyImplyLeading: false,
            // Floating back button
            leading: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.full),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withOpacity(0.3),
                          ),
                        ),
                        child: const Icon(Icons.arrow_back_ios_new,
                            size: 16, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Floating save button
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: _saved
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          await HistoryService.addScan(product);
                          if (mounted) {
                            setState(() {
                              _saved = true;
                              _saving = false;
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: const Text('Saved to history!'),
                                backgroundColor: AppColors.primary,
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.sm),
                                ),
                              ),
                            );
                          }
                        },
                  child: Center(
                    child: ClipRRect(
                      borderRadius:
                          BorderRadius.circular(AppRadius.full),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _saved
                                ? Colors.green.withOpacity(0.3)
                                : Colors.white.withOpacity(0.2),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withOpacity(0.3),
                            ),
                          ),
                          child: _saving
                              ? const Padding(
                                  padding: EdgeInsets.all(10),
                                  child: CircularProgressIndicator(
                                      color: Colors.white, strokeWidth: 2),
                                )
                              : Icon(
                                  _saved
                                      ? Icons.bookmark_rounded
                                      : Icons.bookmark_add_outlined,
                                  size: 18,
                                  color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: BoxDecoration(
                  gradient: _headerGradient,
                ),
                child: Stack(
                  children: [
                    // Subtle radial glow
                    Positioned(
                      top: 40,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          width: 200,
                          height: 200,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.white.withOpacity(0.06),
                                blurRadius: 60,
                                spreadRadius: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(height: 48),
                          product.imageUrl.isNotEmpty
                              ? Container(
                                  width: 88,
                                  height: 88,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.15),
                                      width: 1,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(23),
                                    child: CachedNetworkImage(
                                      imageUrl: product.imageUrl,
                                      width: 88,
                                      height: 88,
                                      fit: BoxFit.cover,
                                      placeholder: (context, url) => const Center(
                                        child: SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      ),
                                      errorWidget: (context, url, error) => Container(
                                        color: Colors.white.withOpacity(0.12),
                                        child: Icon(
                                          product.isVeg
                                              ? Icons.eco_rounded
                                              : Icons.restaurant_rounded,
                                          size: 44,
                                          color: Colors.white.withOpacity(0.8),
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              : Container(
                                  width: 88,
                                  height: 88,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.15),
                                      width: 1,
                                    ),
                                  ),
                                  child: Icon(
                                    product.isVeg
                                        ? Icons.eco_rounded
                                        : Icons.restaurant_rounded,
                                    size: 44,
                                    color: Colors.white.withOpacity(0.8),
                                  ),
                                ),
                          const SizedBox(height: 16),
                          Text(
                            product.name,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            product.brand,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.white.withOpacity(0.65),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        height: 40,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Theme.of(context).scaffoldBackgroundColor,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                children: [
                  // Badges row
                  if (product.analysis != null)
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.base),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(AppRadius.base),
                        boxShadow: AppShadows.soft,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          product.analysis!.isVegetarian
                              ? TagBadge.veg()
                              : TagBadge.nonVeg(),
                          TagBadge.nutriScore(product.analysis!.nutriScore),
                          // Determine limit type based on score
                          TagBadge.recommendation(
                            product.healthScore >= 70
                                ? 'EAT'
                                : (product.healthScore >= 40 ? 'LIMIT' : 'AVOID'),
                          ),
                        ],
                      ),
                    ),
                  if (product.analysis != null) const SizedBox(height: AppSpacing.xl),

                  // 3. HEALTH SCORE
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(AppRadius.base),
                      boxShadow: AppShadows.soft,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'Overall Health Score',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        HealthScoreWidget(score: product.healthScore.toDouble(), size: 160),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          product.analysis?.verdict ?? product.recommendation,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: _recommendationColor,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        if (product.analysis != null) ...[
                          if (product.analysis!.ingredients.isEmpty || (product.analysis!.ingredients.length / (product.analysis!.ingredients.length + product.analysis!.unknownIngredients.length)) < 0.3)
                            const Padding(
                              padding: EdgeInsets.only(top: 4, bottom: 4),
                              child: Text(
                                '(limited ingredient data)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textHint,
                                ),
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            'Analyzed ${product.analysis!.ingredients.length} of ${product.analysis!.ingredients.length + product.analysis!.unknownIngredients.length} ingredients',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textHint,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // 3b. SUMMARY SENTENCE
                  if (product.analysis != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(color: AppColors.primary.withOpacity(0.15)),
                      ),
                      child: Text(
                        _generateSummarySentence(),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          fontStyle: FontStyle.italic,
                          color: AppColors.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],

                  if (product.analysis != null) ...[
                    // 4. ALLERGEN BANNER (only if not empty)
                    if (product.analysis!.allergens.isNotEmpty) ...[
                      AllergenBanner(allergens: product.analysis!.allergens),
                      const SizedBox(height: AppSpacing.md),
                    ],

                    // 5. NOVA + NUTRI-SCORE
                    NovaScoreCard(novaScore: product.analysis!.novaScore),
                    const SizedBox(height: AppSpacing.md),
                    NutriScoreWidget(score: product.analysis!.nutriScore),
                    const SizedBox(height: AppSpacing.xl),

                    // 6. NUTRITION TABLE (New Widget)
                    NutritionTableWidget(
                      nutriments: product.analysis!.nutriments,
                      flags: product.analysis!.nutritionFlags,
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // 7. INGREDIENTS SECTION (Redesigned)
                    IngredientsSection(analysisResult: product.analysis!),
                    const SizedBox(height: AppSpacing.xl),
                  ],

                  // 8 & 9. PROS AND CONS
                  if (!(product.pros.isEmpty && (product.analysis == null || product.analysis!.ingredients.length < 2))) ...[
                    InfoCard(
                      title: 'Pros',
                      icon: Icons.thumb_up_rounded,
                      iconColor: AppColors.success,
                      initiallyExpanded: true,
                      child: product.pros.isEmpty
                          ? _buildEmptyState('No notable benefits identified from matched ingredients', Icons.sentiment_satisfied)
                          : Column(
                              children: product.pros
                                  .map((pro) => _buildListItem(pro, Icons.check_circle_rounded, AppColors.success))
                                  .toList(),
                            ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (!(product.cons.isEmpty && (product.analysis == null || product.analysis!.ingredients.length < 2))) ...[
                    InfoCard(
                      title: 'Watch out for',
                      icon: Icons.thumb_down_rounded,
                      iconColor: AppColors.error,
                      initiallyExpanded: true,
                      child: product.cons.isEmpty
                          ? _buildEmptyState('No specific concerns found from matched ingredients', Icons.check_circle_outline, color: AppColors.success)
                          : Column(
                              children: product.cons
                                  .map((con) => _buildListItem(con, Icons.cancel_rounded, AppColors.error))
                                  .toList(),
                            ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                  ],

                  // Save to History Button
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: _saved
                            ? const LinearGradient(
                                colors: [Color(0xFF22C55E), Color(0xFF16A34A)])
                            : AppGradients.primaryButton,
                        borderRadius:
                            BorderRadius.circular(AppRadius.lg),
                        boxShadow: AppShadows.glow,
                      ),
                      child: ElevatedButton.icon(
                        onPressed: _saved || _saving
                            ? null
                            : () async {
                                setState(() => _saving = true);
                                await HistoryService.addScan(product);
                                if (mounted) {
                                  setState(() {
                                    _saved = true;
                                    _saving = false;
                                  });
                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(SnackBar(
                                    content:
                                        const Text('Saved to history!'),
                                    backgroundColor: AppColors.primary,
                                    behavior: SnackBarBehavior.floating,
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                            AppRadius.sm)),
                                  ));
                                }
                              },
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2))
                            : Icon(
                                _saved
                                    ? Icons.check_circle_rounded
                                    : Icons.bookmark_add_outlined,
                                color: Colors.white),
                        label: Text(
                            _saved
                                ? 'Saved to History'
                                : 'Save to History',
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.white)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.lg),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListItem(String text, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String text, IconData icon, {Color color = AppColors.textHint}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color, fontSize: 14, fontStyle: FontStyle.italic),
            ),
          ),
        ],
      ),
    );
  }

}

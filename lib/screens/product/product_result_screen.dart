import 'package:flutter/material.dart';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import '../../theme/app_theme.dart';
import '../../widgets/health_score_widget.dart';
import '../../widgets/tag_badge.dart';
import '../../widgets/info_card.dart';
import '../../models/analysis_result.dart';
import '../../models/product_model.dart';
import '../../models/verdict.dart';
import '../../models/user_profile_model.dart';
import '../../services/allergy_checker.dart';
import '../../services/api_service.dart';
import '../../services/goal_evaluator.dart';
import '../../services/history_service.dart';
import '../../services/meal_recommendation_service.dart';
import '../../services/user_profile_service.dart';
import '../../widgets/result/nova_score_card.dart';
import '../../widgets/result/nutri_score_widget.dart';
import '../../widgets/result/allergen_banner.dart';
import '../../widgets/result/ingredients_section.dart';
import '../../widgets/result/nutrition_section.dart';
import '../../widgets/result/nutrition_table_widget.dart';
import '../../engine/scorer.dart';
import '../../models/nutrition_flag.dart';
import '../../data/db_loader.dart';
import '../../models/ingredient_model.dart';
import '../../widgets/result/ingredient_detail_sheet.dart';
import '../../services/auth_service.dart';
import '../auth/login_screen.dart';

class ProductResultScreen extends StatefulWidget {
  final ProductModel product;

  const ProductResultScreen({super.key, required this.product});

  @override
  State<ProductResultScreen> createState() => _ProductResultScreenState();
}

class _ProductResultScreenState extends State<ProductResultScreen> {
  bool _saved = false;
  bool _saving = false;
  late ProductModel _displayProduct;
  bool _hasPersonalData = false;
  UserProfileModel? _userProfile;

  ProductModel get product => _displayProduct;

  @override
  void initState() {
    super.initState();
    _displayProduct = widget.product;
    _hasPersonalData = widget.product.analysis?.hasPersonalData ?? false;
    _refreshForCurrentProfile();
  }

  Future<void> _refreshForCurrentProfile() async {
    final profile = await UserProfileService().current();
    final refreshed =
        await ApiService.reanalyzeWithCurrentProfile(widget.product);
    if (!mounted) return;
    setState(() {
      _displayProduct = refreshed;
      _userProfile = profile;
      _hasPersonalData = profile.hasPersonalData;
    });
  }

  Color get _recommendationColor {
    switch (product.verdict) {
      case Verdict.safe:
        return AppColors.success;
      case Verdict.avoid:
        return AppColors.error;
      case Verdict.caution:
        return AppColors.warning;
    }
  }

  IconData get _recommendationIcon {
    switch (product.verdict) {
      case Verdict.safe:
        return Icons.check_circle_rounded;
      case Verdict.avoid:
        return Icons.cancel_rounded;
      case Verdict.caution:
        return Icons.warning_rounded;
    }
  }

  Gradient get _headerGradient {
    switch (product.verdict) {
      case Verdict.safe:
        return const LinearGradient(
          colors: [Color(0xFF22C55E), Color(0xFF16A34A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
      case Verdict.caution:
        return const LinearGradient(
          colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
      case Verdict.avoid:
        return const LinearGradient(
          colors: [Color(0xFFEF4444), Color(0xFFDC2626)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
    }
  }

  String _generateSummarySentence() {
    if (product.analysis == null) return 'Review the ingredients below for details.';
    final a = product.analysis!;
    final displayNova = _effectiveDisplayNova(a);
    if (displayNova == 4 && a.healthScore < 50) return 'This is a heavily processed product with concerning additives.';
    final hasRedFlags = a.nutritionFlags.any((f) => f.severity == NutritionSeverity.red);
    final redFlagNames = a.nutritionFlags.where((f) => f.severity == NutritionSeverity.red).map((f) => f.label.toLowerCase()).join(' and ');
    if (hasRedFlags && displayNova >= 3) return 'High in $redFlagNames and moderately processed.';
    if (a.healthScore >= 75) return 'Relatively clean ingredient list. ${a.safeCount} safe ingredients found.';
    return 'Mixed profile — review the ingredients below for details.';
  }

  /// UI-only NOVA consistency: does not alter stored analysis score.
  int _effectiveDisplayNova(AnalysisResult a) {
    final text = [
      ...a.ingredients.map((i) => i.name),
      ...a.unknownIngredients,
      ...(a.offData?.additivesTags ?? const <String>[]),
    ].join(' ').toLowerCase();

    final industrialMatches = RegExp(r'\be(?:1|4)\d{2}[a-z]?\b')
        .allMatches(text)
        .map((m) => m.group(0)!)
        .toSet();

    int nova = a.novaScore;
    if (industrialMatches.length >= 2) {
      if (nova < 4) nova = 4;
    } else if (industrialMatches.isNotEmpty || a.offData?.novaGroup != null) {
      final offNova = a.offData?.novaGroup ?? 0;
      final floor = offNova >= 4 ? 4 : 3;
      if (nova < floor) nova = floor;
    }
    return nova.clamp(1, 4);
  }

  String? _nutriScoreSourceNote(AnalysisResult a) {
    final offGrade = a.offData?.nutriScoreGrade?.trim().toLowerCase() ?? '';
    if (a.nutriScore.isNotEmpty &&
        (offGrade.isEmpty || offGrade == 'unknown' || offGrade == 'not-applicable')) {
      return 'calculated by KYB';
    }
    return null;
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
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 20),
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
                          TagBadge.recommendation(product.verdict.upperLabel),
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
                          'Product Quality',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        HealthScoreWidget(score: product.healthScore.toDouble(), size: 160),
                        if (product.analysis != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: (product.analysis!.confidence ==
                                          ScoreConfidence.high
                                      ? AppColors.success
                                      : (product.analysis!.confidence ==
                                              ScoreConfidence.partial
                                          ? AppColors.warning
                                          : AppColors.error))
                                  .withOpacity(0.12),
                              borderRadius:
                                  BorderRadius.circular(AppRadius.full),
                            ),
                            child: Text(
                              product.analysis!.confidenceLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: product.analysis!.confidence ==
                                        ScoreConfidence.high
                                    ? AppColors.success
                                    : (product.analysis!.confidence ==
                                            ScoreConfidence.partial
                                        ? AppColors.warning
                                        : AppColors.error),
                              ),
                            ),
                          ),
                          if (!product.analysis!.nutritionAvailable)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text(
                                'Nutrition values not available for this scan',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textSecondary,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          if (product.analysis!.breakdown != null) ...[
                            const SizedBox(height: 12),
                            _buildScoreBreakdownRow(
                                product.analysis!.breakdown!),
                          ],
                          if (product.analysis!.ingredients.isEmpty ||
                              ((product.analysis!.ingredients.length +
                                          product.analysis!.unknownIngredients
                                              .length) >
                                      0 &&
                                  (product.analysis!.ingredients.length /
                                          (product.analysis!.ingredients
                                                  .length +
                                              product.analysis!
                                                  .unknownIngredients.length)) <
                                      0.3))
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
                            'Ingredients analysed: ${product.analysis!.ingredients.length} of ${product.analysis!.ingredients.length + product.analysis!.unknownIngredients.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textHint,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Source: ${product.analysis!.displayScanSource}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (product.analysis!.displayScanSource ==
                                  'label photo' &&
                              product.analysis!.nutritionAvailable)
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Text(
                                'Nutrition values merged from Open Food Facts',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textHint,
                                ),
                              ),
                            ),
                          if (product.analysis!.isMealEstimate) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.deepOrange.withValues(alpha: 0.08),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm),
                                border: Border.all(
                                  color:
                                      Colors.deepOrange.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.restaurant_menu_rounded,
                                          size: 16, color: Colors.deepOrange),
                                      SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Meal estimate from a reference recipe, not a measured value',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.deepOrange,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (product.analysis!.mealSource.isNotEmpty ||
                                      product.analysis!.mealPortionG != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      [
                                        if (product.analysis!.mealPortionG !=
                                            null)
                                          'Typical portion: ~${product.analysis!.mealPortionG} g (values per 100 g)',
                                        if (product
                                            .analysis!.mealSource.isNotEmpty)
                                          'Ref: ${product.analysis!.mealSource}',
                                      ].join(' • '),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Never assume a meal is allergen- or restriction-safe solely because an ingredient was not detected or listed.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontStyle: FontStyle.italic,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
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

                  // 3c. PERSONAL VERDICT OR SETUP BANNER
                  _buildPersonalSection(),
                  if (product.analysis != null &&
                      _userProfile != null &&
                      (product.analysis!.isMealEstimate ||
                          _userProfile!.hasPersonalData ||
                          _userProfile!.hasHealthData)) ...[
                    const SizedBox(height: AppSpacing.md),
                    _buildPersonalizedNutritionContext(
                      product.analysis!,
                      _userProfile!,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),

                  if (product.analysis != null) ...[
                    // 4. ALLERGEN BANNER (only if not empty)
                    if (product.analysis!.allergens.isNotEmpty) ...[
                      AllergenBanner(
                        allergens: product.analysis!.allergens,
                        userAllergies: _userProfile?.allergies ?? const [],
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],

                    // 5. NOVA + NUTRI-SCORE
                    NovaScoreCard(
                        novaScore: _effectiveDisplayNova(product.analysis!)),
                    const SizedBox(height: AppSpacing.md),
                    NutriScoreWidget(
                      score: product.analysis!.nutriScore,
                      sourceNote: _nutriScoreSourceNote(product.analysis!),
                    ),
                    if (product.analysis!.offData != null &&
                        product.analysis!.offData!.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      _buildOffCrossCheckCard(product.analysis!.offData!),
                    ],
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
        ),
      ),
        ],
      ),
    );
  }

  Widget _buildPersonalSection() {
    final verdictColor = _recommendationColor;
    final reasons = product.verdictReasons;
    final hasEstimatedProxy = _hasPersonalData &&
        (product.analysis?.personalWarnings
                .any((w) => w.estimatedFromIngredients) ??
            false);

    return Column(
      children: [
        // Verdict card: labelled "Personal Verdict" when hasPersonalData, "General" otherwise
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: verdictColor.withOpacity(0.08),
            borderRadius: BorderRadius.circular(AppRadius.base),
            border: Border.all(color: verdictColor.withOpacity(0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    _hasPersonalData ? 'Personal Verdict' : 'General',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const Spacer(),
                  if (product.analysis != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (product.analysis!.nutritionAvailable
                                ? AppColors.success
                                : AppColors.warning)
                            .withOpacity(0.15),
                        borderRadius: BorderRadius.circular(AppRadius.full),
                      ),
                      child: Text(
                        product.analysis!.confidenceLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: product.analysis!.nutritionAvailable
                              ? AppColors.success
                              : AppColors.warning,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              // Large coloured Verdict badge (Safe / Caution / Avoid)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: verdictColor,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                  boxShadow: [
                    BoxShadow(
                      color: verdictColor.withOpacity(0.28),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_recommendationIcon, color: Colors.white, size: 22),
                    const SizedBox(width: 8),
                    Text(
                      product.verdict.label,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
              if (reasons.isNotEmpty) ...[
                const SizedBox(height: 12),
                ...reasons.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.circle,
                          size: 6,
                          color: verdictColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textPrimary,
                                  height: 1.4,
                                ),
                              ),
                              if (hasEstimatedProxy &&
                                  r.toLowerCase().contains(
                                      'estimated from ingredients'))
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color:
                                          AppColors.warning.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'estimated from ingredients',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.warning,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (!_hasPersonalData) ...[
          const SizedBox(height: AppSpacing.md),
          GestureDetector(
            onTap: () => AuthService().isLoggedIn
                ? Navigator.of(context).pushNamed('/onboarding').then((_) => _refreshForCurrentProfile())
                : Navigator.of(context).pushNamed('/login', arguments: AuthReturnDestination(route: '/product', arguments: widget.product)),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.base),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.06),
                borderRadius: BorderRadius.circular(AppRadius.base),
                border: Border.all(color: AppColors.primary.withOpacity(0.2)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.person_add_alt_1_rounded,
                      color: AppColors.primary, size: 22),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Add conditions or allergies for a personal verdict',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Set up your profile for a personal verdict',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      color: AppColors.primary, size: 20),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildOffCrossCheckCard(OffCrossCheck off) {
    final result = product.analysis;
    final parts = <String>[
      if (off.novaGroup != null) 'NOVA ${off.novaGroup}',
      if (off.nutriScoreGrade != null && off.nutriScoreGrade!.isNotEmpty)
        'Nutri-Score ${off.nutriScoreGrade!.toUpperCase()}',
    ];
    String cleanTag(String tag) {
      var value = tag.trim();
      if (value.startsWith('en:')) value = value.substring(3);
      value = value.replaceAll('-', ' ').replaceAll('_', ' ').trim();
      return value.isEmpty ? '' : value[0].toUpperCase() + value.substring(1);
    }
    final cleanTags = (List<String> tags) => tags.map(cleanTag).where((t) => t.isNotEmpty).toList();

    final additives = cleanTags(off.additivesTags);
    final allergens = cleanTags(off.allergensTags);
    final analysisTags = cleanTags(off.ingredientsAnalysisTags);
    final traces = cleanTags(off.tracesTags);
    final db = IngredientDB();
    final additiveRows = off.additivesTags.map((raw) {
      final code = cleanTag(raw).replaceAll(' ', '').toUpperCase();
      final baseCode = code.replaceFirst(RegExp(r'[A-Z]{1,2}$'), '');
      final ingredient = db.getByCode(code) ?? db.getByCode(baseCode);
      return (code: code, ingredient: ingredient);
    }).toList();
    final detectedAllergens = (result?.allergens ?? const <String>[])
        .map((e) => e.toLowerCase()).toSet();
    final offAllergens = off.allergensTags.map((t) => cleanTag(t).toLowerCase()).toList();
    final missed = offAllergens.where((a) => !detectedAllergens.contains(a)).toList();
    final userAllergies = (_userProfile?.allergies ?? const <String>[])
        .map((a) => a.toLowerCase()).toSet();
    final offNova = off.novaGroup?.toString() ?? 'unknown';
    final kybNova = result?.novaScore.toString() ?? 'unknown';
    final vegOff = analysisTags.firstWhere((t) => t.toLowerCase().contains('vegetarian'), orElse: () => 'not provided');
    final vegKyb = result == null ? 'unknown' : result.isVegetarian ? 'yes' : 'no';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.base),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.base),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: const Text(
                  'OFF reports',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Cross-check only (does not alter score)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textHint,
                  ),
                ),
              ),
            ],
          ),
          if (parts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'OFF reports: ${parts.join(' • ')}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
          if (additiveRows.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('Additives (from Open Food Facts)', style: TextStyle(fontWeight: FontWeight.w700)),
            ...additiveRows.map((row) {
              final ing = row.ingredient;
              final color = ing == null ? AppColors.textHint : _riskColor(ing.risk);
              return ListTile(
                dense: true, contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.circle, size: 10, color: color),
                title: Text(ing == null ? '${row.code} - Not in KYB database' : '${row.code} - ${ing.name} (${ing.type})', style: TextStyle(color: color)),
                onTap: ing == null || result == null ? null : () => IngredientDetailSheet.show(context, ing, result),
              );
            }),
          ],
          if (allergens.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'OFF vs KYB',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          Wrap(spacing: 6, children: [
            _offChip('NOVA $offNova vs $kybNova'),
            _offChip('Vegetarian $vegOff vs $vegKyb'),
            _offChip('Allergens ${allergens.length} vs ${result?.allergens.length ?? 0}'),
          ]),
          ...missed.map((a) {
            final prominent = userAllergies.any((u) => a.contains(u) || u.contains(a));
            return Container(margin: const EdgeInsets.only(top: 6), padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: AppColors.warning.withOpacity(prominent ? .2 : .08), borderRadius: BorderRadius.circular(8), border: prominent ? Border.all(color: AppColors.warning) : null), child: Text('Open Food Facts also lists $a. KYB did not detect it; check the label.', style: TextStyle(color: AppColors.warning, fontWeight: prominent ? FontWeight.w700 : FontWeight.w500)));
          }),
          if (traces.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('May contain (traces): ${traces.join(', ')}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary))),
          if (analysisTags.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Analysis tags: ${analysisTags.join(', ')}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 6),
          const Text(
            'Source: Open Food Facts (ODbL)',
            style: TextStyle(
              fontSize: 10,
              color: AppColors.textHint,
            ),
          ),
        ],
      ),
    );
  }

  Widget _offChip(String label) => Chip(label: Text(label, style: const TextStyle(fontSize: 10)), visualDensity: VisualDensity.compact, padding: EdgeInsets.zero);

  Color _riskColor(RiskLevel risk) => switch (risk) {
    RiskLevel.safe => AppColors.success,
    RiskLevel.caution => AppColors.warning,
    RiskLevel.avoid => AppColors.error,
  };

  Widget _buildScoreBreakdownRow(dynamic breakdown) {
    final nutritionText =
        breakdown.nutrition != null ? '${breakdown.nutrition}/60' : 'N/A';
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        _buildBreakdownChip('Nutrition', nutritionText),
        _buildBreakdownChip('Additives', '${breakdown.additives}/25'),
        _buildBreakdownChip('Processing', '${breakdown.processing}/15'),
      ],
    );
  }

  Widget _buildBreakdownChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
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

  Widget _buildPersonalizedNutritionContext(
    AnalysisResult analysis,
    UserProfileModel profile,
  ) {
    final report = MealRecommendationService.evaluate(
      analysis: analysis,
      profile: profile,
    );
    final goalEval = report.goalEvaluation;
    final meal = report.nutrition;
    final allergy = report.allergyReport;

    final String pillText = goalEval.personalizedScore != null
        ? 'Goal fit ${goalEval.personalizedScore}/100'
        : 'Goal fit N/A';

    Widget macroChip(String label, String val) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(
          '$label $val',
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      );
    }

    Widget compactExpansion(String title, List<String> items) {
      if (items.isEmpty) return const SizedBox.shrink();
      final preview = items.take(2).toList();
      return Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 6),
          dense: true,
          initiallyExpanded: false,
          title: Text(
            title,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          children: preview
              .map(
                (item) => Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• $item',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppShadows.soft,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Your goal fit',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.blueGrey.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Text(
                  pillText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.blueGrey.shade700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            goalEval.summaryHeadline,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
          if (meal.caloriesKcal != null ||
              meal.proteinG != null ||
              meal.fiberG != null ||
              meal.sodiumMg != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (meal.caloriesKcal != null)
                  macroChip(
                      'Energy', '${meal.caloriesKcal!.toStringAsFixed(0)} kcal'),
                if (meal.proteinG != null)
                  macroChip('Protein', '${meal.proteinG!.toStringAsFixed(1)} g'),
                if (meal.fiberG != null)
                  macroChip('Fibre', '${meal.fiberG!.toStringAsFixed(1)} g'),
                if (meal.sodiumMg != null)
                  macroChip('Sodium', '${meal.sodiumMg!.toStringAsFixed(0)} mg'),
              ],
            ),
          ],
          if (allergy.alerts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              allergy.alerts.first.explanation,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
          compactExpansion('Considerations', goalEval.considerations),
          compactExpansion('Suggestions', goalEval.suggestions),
          if (goalEval.dailyContributionPct.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 4),
                dense: true,
                initiallyExpanded: false,
                title: const Text(
                  'Details',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Daily target contribution: ${goalEval.dailyContributionPct.entries.map((e) => '${e.key} ~${e.value}%').join(' • ')}',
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
  }
}

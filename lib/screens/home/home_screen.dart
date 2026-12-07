import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../widgets/section_header.dart';
import '../../widgets/product_card.dart';
import '../../widgets/glass_container.dart';
import '../../models/nutrition_flag.dart';
import '../../models/product_model.dart';
import '../../models/user_profile_model.dart';
import '../../models/verdict.dart';
import '../../services/history_service.dart';
import '../../services/api_service.dart';
import '../../services/user_profile_service.dart';
import '../auth/login_screen.dart';
import '../../services/auth_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<ProductModel> _history = [];
  UserProfileModel _profile = UserProfileModel();
  bool _historyLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final profile = await UserProfileService().current();
    final history = await HistoryService.getHistory();
    if (mounted) {
      setState(() {
        _profile = profile;
        _history = history;
        _historyLoading = false;
      });
    }
  }

  List<ProductModel> get _thisWeekScans {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    return _history.where((p) => p.scannedAt.isAfter(cutoff)).toList();
  }

  int get _weeklyScore {
    final week = _thisWeekScans;
    if (week.isEmpty) return 0;
    final avg =
        week.map((p) => p.healthScore).reduce((a, b) => a + b) / week.length;
    return avg.round();
  }

  ({int safe, int caution, int avoid}) get _weeklyVerdictCounts {
    int safe = 0, caution = 0, avoid = 0;
    for (final p in _thisWeekScans) {
      switch (p.verdict) {
        case Verdict.safe:
          safe++;
          break;
        case Verdict.caution:
          caution++;
          break;
        case Verdict.avoid:
          avoid++;
          break;
      }
    }
    return (safe: safe, caution: caution, avoid: avoid);
  }

  String get _insightOfTheDay {
    if (_history.isEmpty) {
      return 'Scan a packaged food or estimate a meal to unlock your daily nutrition insight.';
    }
    final recent = _history.take(5).toList();
    final n = recent.length;

    // Count high (red) nutrition flags across the last up to 5 scans
    final concernCounts = <String, int>{};
    for (final p in recent) {
      final flags = p.analysis?.nutritionFlags ?? const <NutritionFlag>[];
      for (final f in flags) {
        if (f.severity == NutritionSeverity.red) {
          final key = f.label.toLowerCase();
          concernCounts[key] = (concernCounts[key] ?? 0) + 1;
        }
      }
    }

    if (concernCounts.isNotEmpty) {
      final top = concernCounts.entries
          .reduce((a, b) => a.value >= b.value ? a : b);
      return '${top.value} of your last $n scan${n == 1 ? '' : 's'} ${top.value == 1 ? 'was' : 'were'} high in ${top.key}.';
    }

    final avoidCount = recent.where((p) => p.verdict == Verdict.avoid).length;
    if (avoidCount > 0) {
      return '$avoidCount of your last $n scan${n == 1 ? '' : 's'} received an Avoid verdict.';
    }

    final safeCount = recent.where((p) => p.verdict == Verdict.safe).length;
    if (safeCount == n) {
      return 'All $n of your last scan${n == 1 ? '' : 's'} rated Safe — great choices!';
    }
    return '$safeCount of your last $n scan${n == 1 ? '' : 's'} rated Safe.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadData,
          color: AppColors.primary,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl, AppSpacing.base, AppSpacing.xl, 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.sm),
                // 1. Greeting + Avatar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _getGreeting(),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _profile.name.isNotEmpty ? _profile.name : 'Guest',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const CircleAvatar(
                      radius: 24,
                      backgroundColor: AppColors.card,
                      backgroundImage: AssetImage('assets/images/avatar.png'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),

                // 2. Search Bar
                GlassContainer(
                  opacity: 0.75,
                  blur: 20,
                  borderRadius: AppRadius.base,
                  child: TextField(
                    readOnly: true,
                    onTap: () => Navigator.of(context).pushNamed('/search'),
                    decoration: const InputDecoration(
                      hintText: 'Search products by name...',
                      hintStyle:
                          TextStyle(color: AppColors.textHint, fontSize: 15),
                      prefixIcon: Padding(
                        padding: EdgeInsets.only(left: 16, right: 8),
                        child: Icon(Icons.search_rounded,
                            color: AppColors.textHint, size: 22),
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),

                // 3. Hero Health Card (Weekly Score Ring + Safe/Caution/Avoid chips)
                _buildHeroHealthCard(),
                const SizedBox(height: AppSpacing.xl),

                // 4. Your Profile Strip
                _buildProfileStrip(),
                const SizedBox(height: AppSpacing.xl),

                // 5. Recent Scans Carousel (or Empty State)
                SectionHeader(
                  title: 'Recent scans',
                  actionText: _history.isNotEmpty ? 'See all' : null,
                  onAction:
                      _history.isNotEmpty ? () => _navigateToHistory(context) : null,
                ),
                const SizedBox(height: AppSpacing.md),
                _buildRecentScansSection(),
                const SizedBox(height: AppSpacing.xl),

                // 6. Insight of the day
                _buildInsightCard(),
                const SizedBox(height: AppSpacing.lg),

                // 7. Try a meal estimate
                _buildMealEstimateCard(),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHealthCard() {
    final week = _thisWeekScans;
    final counts = _weeklyVerdictCounts;
    final score = _weeklyScore;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: AppGradients.scoreCard,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.glow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'This Week',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.7),
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Weekly Score',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      week.isEmpty
                          ? 'No scans this week yet'
                          : '${week.length} scan${week.length == 1 ? '' : 's'} this week',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 88,
                height: 88,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 88,
                      height: 88,
                      child: CircularProgressIndicator(
                        value: week.isEmpty ? 0.0 : (score / 100.0).clamp(0.0, 1.0),
                        strokeWidth: 7,
                        backgroundColor: Colors.white.withValues(alpha: 0.18),
                        valueColor:
                            const AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _historyLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                week.isEmpty ? '--' : '$score',
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                        Text(
                          'score',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildVerdictCountChip(
                  'Safe', counts.safe, const Color(0xFF4ADE80)),
              _buildVerdictCountChip(
                  'Caution', counts.caution, const Color(0xFFFBBF24)),
              _buildVerdictCountChip(
                  'Avoid', counts.avoid, const Color(0xFFF87171)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVerdictCountChip(String label, int count, Color dotColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            '$label: $count',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileStrip() {
    final conditions = _profile.healthConditions
        .where((c) => c.trim().isNotEmpty)
        .toList();
    final allergies =
        _profile.allergies.where((a) => a.trim().isNotEmpty).toList();
    final hasAny = conditions.isNotEmpty || allergies.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.base),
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
              const Text(
                'Your profile',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              if (AuthService().isLoggedIn) GestureDetector(
                onTap: () => Navigator.of(context)
                    .pushNamed('/onboarding')
                    .then((_) => _loadData()),
                child: Text(
                  hasAny ? 'Edit' : 'Add',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!AuthService().isLoggedIn)
            TextButton.icon(
              onPressed: () => Navigator.of(context).pushNamed('/login',
                arguments: const AuthReturnDestination(route: '/main')),
              icon: const Icon(Icons.login),
              label: const Text('Sign in to personalize'),
            )
          else if (!hasAny)
            GestureDetector(
              onTap: () => Navigator.of(context)
                  .pushNamed('/onboarding')
                  .then((_) => _loadData()),
              child: Row(
                children: [
                  Icon(Icons.person_add_alt_1_rounded,
                      size: 18, color: AppColors.primary),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Add health conditions or allergies for personal verdicts',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      size: 18, color: AppColors.textHint),
                ],
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...conditions.map((c) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(AppRadius.full),
                      ),
                      child: Text(
                        c,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    )),
                ...allergies.map((a) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppRadius.full),
                      ),
                      child: Text(
                        '$a allergy',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.warning,
                        ),
                      ),
                    )),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildRecentScansSection() {
    if (_historyLoading) {
      return const SizedBox(
        height: 180,
        child: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (_history.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.primary.withValues(alpha: 0.08),
              AppColors.primaryLight.withValues(alpha: 0.04),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.15)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: AppShadows.soft,
              ),
              child: const Icon(
                Icons.qr_code_scanner_rounded,
                size: 40,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const Text(
              'No scans yet',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Scan a barcode, read a label, or estimate a meal to see your history here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _navigateToScan(context),
                icon: const Icon(Icons.qr_code_scanner_rounded,
                    size: 18, color: Colors.white),
                label: const Text(
                  'Scan your first product',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 210,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _history.take(10).length,
        itemBuilder: (context, index) {
          final product = _history[index];
          return ProductCard(
            product: product,
            compact: true,
            onTap: () async {
              final refreshed =
                  await ApiService.reanalyzeWithCurrentProfile(product);
              if (!context.mounted) return;
              Navigator.of(context).pushNamed('/product', arguments: refreshed);
            },
          );
        },
      ),
    );
  }

  Widget _buildInsightCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.base),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.base),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.soft,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: const Icon(Icons.lightbulb_outline_rounded,
                color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Insight of the day',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _insightOfTheDay,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMealEstimateCard() {
    return InkWell(
      onTap: () => _navigateToScan(context),
      borderRadius: BorderRadius.circular(AppRadius.base),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.base),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.primary.withValues(alpha: 0.12),
              AppColors.primaryLight.withValues(alpha: 0.05),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(AppRadius.base),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
          boxShadow: AppShadows.soft,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: const Icon(Icons.restaurant_menu_rounded,
                  color: AppColors.primary, size: 24),
            ),
            const SizedBox(width: AppSpacing.md),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Try a meal estimate',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Search ~40 Indian dishes for an estimated verdict',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: AppColors.primary, size: 22),
          ],
        ),
      ),
    );
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  void _navigateToScan(BuildContext context) {
    DefaultTabController.maybeOf(context)?.animateTo(1);
  }

  void _navigateToHistory(BuildContext context) {
    DefaultTabController.maybeOf(context)?.animateTo(2);
  }
}

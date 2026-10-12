import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:ui';
import '../../theme/app_theme.dart';
import '../../widgets/section_header.dart';
import '../../widgets/product_card.dart';
import '../../widgets/glass_container.dart';
import '../../models/product_model.dart';
import '../../models/user_profile_model.dart';
import '../../services/history_service.dart';
import '../../services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<ProductModel> _history = [];
  bool _historyLoading = true;
  String _userName = 'User';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final history = await HistoryService.getHistory();
    if (mounted) {
      setState(() {
        _userName = prefs.getString('profile_name') ?? 'User';
        _history = history;
        _historyLoading = false;
      });
    }
  }

  // Compute average health score from real history
  int get _weeklyScore {
    if (_history.isEmpty) return 0;
    final recent = _history.take(7).toList();
    final avg = recent.map((p) => p.healthScore).reduce((a, b) => a + b) /
        recent.length;
    return avg.round();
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
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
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
                          _userName,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                    const CircleAvatar(
                      radius: 24,
                      backgroundColor: AppColors.card,
                      backgroundImage: AssetImage('assets/images/avatar.png'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),

                // Glass search bar (decorative — tap launches scan)
                GlassContainer(
                  opacity: 0.75,
                  blur: 20,
                  borderRadius: AppRadius.base,
                  child: TextField(
                    readOnly: true,
                    onTap: () => Navigator.of(context).pushNamed('/search'),
                    decoration: InputDecoration(
                      hintText: 'Search products by name...',
                      hintStyle: const TextStyle(
                          color: AppColors.textHint, fontSize: 15),
                      prefixIcon: const Padding(
                        padding: EdgeInsets.only(left: 16, right: 8),
                        child: Icon(Icons.search_rounded,
                            color: AppColors.textHint, size: 22),
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 16),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),

                // Quick Actions
                SectionHeader(title: 'Quick Actions'),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    _buildQuickAction(
                      context,
                      icon: Icons.qr_code_scanner_rounded,
                      label: 'Scan',
                      color: AppColors.primary,
                      onTap: () => _navigateToScan(context),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    _buildQuickAction(
                      context,
                      icon: Icons.edit_note_rounded,
                      label: 'Manual',
                      color: const Color(0xFF6366F1),
                      onTap: () => _showManualEntryDialog(context),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    _buildQuickAction(
                      context,
                      icon: Icons.document_scanner_rounded,
                      label: 'OCR Label',
                      color: AppColors.primaryLight,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context).pushNamed('/ocr');
                      },
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxl),

                // Health Score Summary — driven by real history
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    gradient: AppGradients.scoreCard,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    boxShadow: AppShadows.glow,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Your Health',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.white.withOpacity(0.65),
                                fontWeight: FontWeight.w500,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Weekly Score',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.18),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.full),
                              ),
                              child: Text(
                                _history.isEmpty
                                    ? 'No scans yet'
                                    : '${_history.length} product${_history.length == 1 ? '' : 's'} scanned',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Live score circle
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withOpacity(0.12),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.2),
                            width: 2,
                          ),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _historyLoading
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      _history.isEmpty
                                          ? '--'
                                          : '$_weeklyScore',
                                      style: const TextStyle(
                                        fontSize: 34,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                              Text(
                                'score',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.white.withOpacity(0.6),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),

                // Recent Scans — from real HistoryService
                SectionHeader(
                  title: 'Recent Scans',
                  actionText: 'See all',
                  onAction: () => _navigateToHistory(context),
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  height: 210,
                  child: _historyLoading
                      ? const Center(
                          child: CircularProgressIndicator(
                              color: AppColors.primary))
                      : _history.isNotEmpty
                          ? ListView.builder(
                              scrollDirection: Axis.horizontal,
                              itemCount: _history.take(10).length,
                              itemBuilder: (context, index) {
                                final product = _history[index];
                                return ProductCard(
                                  product: product,
                                  compact: true,
                                  onTap: () {
                                    Navigator.of(context).pushNamed(
                                      '/product',
                                      arguments: product,
                                    );
                                  },
                                );
                              },
                            )
                          : Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.document_scanner_outlined,
                                    size: 48,
                                    color: AppColors.textHint.withOpacity(0.4),
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'No scans yet — try the Scan tab!',
                                    style:
                                        TextStyle(color: AppColors.textHint),
                                  ),
                                ],
                              ),
                            ),
                ),
                const SizedBox(height: AppSpacing.xxl),
              ],
            ),
          ),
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
    // Switch to Scan tab via MainShell index 1
    DefaultTabController.maybeOf(context)?.animateTo(1);
  }

  void _navigateToHistory(BuildContext context) {
    DefaultTabController.maybeOf(context)?.animateTo(2);
  }

  void _showManualEntryDialog(BuildContext context) {
    final nameController = TextEditingController();
    final ingredientsController = TextEditingController();
    bool isLoading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ClipRRect(
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.xl,
                MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl,
              ),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.92),
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppRadius.xl)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.divider,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const Text(
                    'Manual Entry',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Type the product name and ingredients',
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 14),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Product Name',
                      hintText: 'e.g. Maggi Noodles',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.base),
                  TextField(
                    controller: ingredientsController,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Ingredients',
                      hintText:
                          'e.g. wheat flour, salt, sugar, E211, E102...',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: AppGradients.primaryButton,
                        borderRadius:
                            BorderRadius.circular(AppRadius.lg),
                        boxShadow: AppShadows.glow,
                      ),
                      child: ElevatedButton(
                        onPressed: isLoading
                            ? null
                            : () async {
                                final name =
                                    nameController.text.trim();
                                final ings =
                                    ingredientsController.text.trim();
                                if (ings.isEmpty) return;
                                setModalState(
                                    () => isLoading = true);
                                try {
                                  final prefs =
                                      await SharedPreferences
                                          .getInstance();
                                  final profile = UserProfileModel(
                                    name: prefs.getString(
                                            'profile_name') ??
                                        'User',
                                    email: prefs.getString(
                                            'profile_email') ??
                                        '',
                                    healthConditions:
                                        prefs.getStringList(
                                                'health_conditions') ??
                                            [],
                                    allergies: prefs.getStringList(
                                            'allergies') ??
                                        [],
                                    dietType: prefs.getString(
                                            'diet_type') ??
                                        'Standard',
                                    goal: prefs.getString('goal') ??
                                        'Maintain health',
                                  );
                                  final product =
                                      await ApiService.analyzeIngredients(
                                    ingredients: ings,
                                    productName: name.isEmpty
                                        ? 'Scanned Product'
                                        : name,
                                    userProfile: profile,
                                  );
                                  if (ctx.mounted) {
                                    Navigator.pop(ctx);
                                    Navigator.of(context).pushNamed(
                                        '/product',
                                        arguments: product);
                                  }
                                } catch (e) {
                                  setModalState(
                                      () => isLoading = false);
                                  if (ctx.mounted) {
                                    ScaffoldMessenger.of(ctx)
                                        .showSnackBar(SnackBar(
                                      content: Text(
                                          'Analysis failed: $e',
                                          style: const TextStyle(
                                              color: Colors.white)),
                                      backgroundColor:
                                          AppColors.error,
                                    ));
                                  }
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.lg),
                          ),
                        ),
                        child: isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2),
                              )
                            : const Text('Analyse',
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: AppColors.border, width: 1),
            ),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(icon, color: color, size: 26),
                ),
                const SizedBox(height: 10),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

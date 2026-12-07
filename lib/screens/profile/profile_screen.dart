import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/user_profile_model.dart';
import '../../services/auth_service.dart';
import '../../services/history_service.dart';
import '../../services/profile_calculator.dart';
import '../../services/user_profile_service.dart';
import '../../theme/app_theme.dart';
import '../auth/onboarding_screen.dart';
import '../auth/login_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _auth = AuthService();
  final _profileService = UserProfileService();

  UserProfileModel? _profile;
  bool _isLoading = true;
  bool _isSigningOut = false;
  StreamSubscription<AuthState>? _authSub;
  bool get _isAuthenticated => _profileService.isAuthenticated;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    try {
      _authSub = _auth.onAuthStateChange.listen((_) {
        if (mounted) _loadProfile();
      });
    } catch (_) {
      // Supabase not initialized in isolated unit tests
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() => _isLoading = true);
    try {
      final profile = await _profileService.getProfile(forceRefresh: true);
      if (mounted) {
        setState(() {
          _profile = profile;
          _isLoading = false;
        });
        if (_isAuthenticated && _profileService.pendingGuestTransfer != null) {
          final pending = _profileService.pendingGuestTransfer!;
          _profileService.pendingGuestTransfer = null;
          _promptGuestTransfer(pending);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _promptGuestTransfer(UserProfileModel guest) async {
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Transfer Guest Preferences?'),
        content: const Text(
          'You explored Know Your Bite as a guest before signing in. Would you like to transfer those guest preferences to your account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Account Profile'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Transfer'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _profileService.saveProfile(
        guest.copyWith(onboardingCompleted: true),
      );
      await _loadProfile();
    }
  }

  Future<void> _signInToPersonalize() async {
    final guest = await _profileService.readLocalGuestProfile();
    if (guest != null && (guest.hasPersonalData || guest.hasHealthData)) {
      _profileService.pendingGuestTransfer = guest;
    }
    if (!mounted) return;
    Navigator.of(context)
        .pushNamed('/login',
            arguments: const AuthReturnDestination(route: '/main', arguments: 3))
        .then((_) => _loadProfile());
  }

  Future<void> _signOut() async {
    setState(() => _isSigningOut = true);
    try {
      await _auth.logoutUser();
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/login');
      }
    } catch (_) {
      if (mounted) setState(() => _isSigningOut = false);
    }
  }

  void _editProfile() => _editSection(0);

  void _editSection(int step) {
    Navigator.of(context)
        .pushNamed(
          '/onboarding',
          arguments: _profile != null
              ? OnboardingArgs(
                  mode: OnboardingMode.editSection,
                  editStep: step,
                  initialProfile: _profile,
                )
              : null,
        )
        .then((changed) {
          if (changed == true) _loadProfile();
        });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.primary))
            : RefreshIndicator(
                onRefresh: _loadProfile,
                color: AppColors.primary,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl, AppSpacing.xl, AppSpacing.xl, 100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title row
                      Row(
                        children: [
                          const Text(
                            'Profile',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const Spacer(),
                          if (_isAuthenticated)
                            GestureDetector(
                              onTap: _editProfile,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 8),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withOpacity(0.08),
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.full),
                                  border: Border.all(
                                      color:
                                          AppColors.primary.withOpacity(0.15)),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.edit_outlined,
                                        size: 14, color: AppColors.primary),
                                    SizedBox(width: 6),
                                    Text(
                                      'Edit',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            ElevatedButton.icon(
                              onPressed: _signInToPersonalize,
                              icon: const Icon(Icons.login_rounded, size: 15),
                              label: const Text('Sign in to personalize'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 8),
                                textStyle: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.full),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      if (!_isAuthenticated) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppSpacing.base),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(AppRadius.base),
                            border: Border.all(
                              color: AppColors.primary.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.person_outline_rounded,
                                  color: AppColors.primary),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Guest mode: Sign in to personalize and save your health profile.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                      ],

                      // Profile hero card (Physical Profile)
                      _buildProfileCard()
                          .animate()
                          .fadeIn(duration: 400.ms)
                          .slideY(begin: 0.05, end: 0),

                      if (_profile?.updatedAt != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Last updated: ${_formatTimestamp(_profile!.updatedAt!)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textHint,
                          ),
                        ),
                      ],

                      const SizedBox(height: AppSpacing.xl),

                      // BMI & Energy Context Card
                      if (_profile?.computedBmi != null)
                        _buildBMICard(_profile!.computedBmi!)
                            .animate(delay: 100.ms)
                            .fadeIn(duration: 400.ms),

                      if (_profile?.computedBmi != null)
                        const SizedBox(height: AppSpacing.xl),

                      // Diet & Food Preferences Card
                          _buildEditableSummaryCard(
                        title: 'Diet & Food Preferences',
                        icon: Icons.restaurant_menu_rounded,
                        onEdit: () => _editSection(1), showEdit: _isAuthenticated,
                        children: [
                          _infoRow('Diet Type', _profile?.dietType ?? 'Standard'),
                          if (_profile?.mealsPerDay != null)
                            _infoRow('Meals / Day', '${_profile!.mealsPerDay} meals'),
                          if (_profile?.preferredCuisines.isNotEmpty == true)
                            _infoRow('Cuisines',
                                _profile!.preferredCuisines.join(', ')),
                          if (_profile?.dietaryRestrictions.isNotEmpty == true)
                            _infoRow('Restrictions',
                                _profile!.dietaryRestrictions.join(', ')),
                          if (_profile?.additionalFoodPreferences.isNotEmpty ==
                              true)
                            _infoRow('Notes',
                                _profile!.additionalFoodPreferences),
                        ],
                      ),

                      const SizedBox(height: AppSpacing.xl),

                      // Allergies, Intolerances & Health Conditions
                      _buildEditableSummaryCard(
                        title: 'Allergies, Intolerances & Conditions',
                        icon: Icons.health_and_safety_outlined,
                        onEdit: () => _editSection(1), showEdit: _isAuthenticated,
                        children: [
                          if (_profile?.allergies.isNotEmpty == true) ...[
                            const Text('Allergies',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _profile!.allergies
                                  .map((a) => _buildAllergenChip(a))
                                  .toList(),
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (_profile?.foodIntolerances.isNotEmpty == true) ...[
                            const Text('Food Intolerances',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _profile!.foodIntolerances
                                  .map((i) => _buildConditionChip(i))
                                  .toList(),
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (_profile?.foodsToAvoid.isNotEmpty == true)
                            _infoRow('Foods to Avoid',
                                _profile!.foodsToAvoid.join(', ')),
                          if (_profile?.healthConditions.isNotEmpty == true) ...[
                            const SizedBox(height: 8),
                            const Text('Health Conditions',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _profile!.healthConditions
                                  .map((c) => _buildConditionChip(c))
                                  .toList(),
                            ),
                          ],
                          if ((_profile?.allergies.isEmpty ?? true) &&
                              (_profile?.foodIntolerances.isEmpty ?? true) &&
                              (_profile?.foodsToAvoid.isEmpty ?? true) &&
                              (_profile?.healthConditions.isEmpty ?? true))
                            Text(
                              'No allergies, intolerances, or conditions added',
                              style: TextStyle(
                                  color: AppColors.textHint, fontSize: 14),
                            ),
                        ],
                      ),

                      const SizedBox(height: AppSpacing.xl),

                      // Activity & Lifestyle Card
                      _buildEditableSummaryCard(
                        title: 'Activity & Lifestyle',
                        icon: Icons.directions_run_rounded,
                        onEdit: () => _editSection(2), showEdit: _isAuthenticated,
                        children: [
                          _infoRow('Activity Level',
                              _profile?.activityLevel ?? 'Not set'),
                          if (_profile?.dailySteps != null)
                            _infoRow('Daily Steps', _profile!.dailySteps!),
                          if (_profile?.exerciseFrequency != null)
                            _infoRow('Exercise Frequency',
                                '${_profile!.exerciseFrequency} days/week'),
                          if (_profile?.exerciseTypes.isNotEmpty == true)
                            _infoRow('Exercise Types',
                                _profile!.exerciseTypes.join(', ')),
                          if (_profile?.workoutDurationMin != null)
                            _infoRow('Workout Duration',
                                '${_profile!.workoutDurationMin} min'),
                          if (_profile?.occupationActivity != null)
                            _infoRow('Occupation',
                                _profile!.occupationActivity!),
                          if (_profile?.sleepDurationHrs != null)
                            _infoRow('Avg Sleep',
                                '${_profile!.sleepDurationHrs!.toStringAsFixed(1)} hrs'),
                        ],
                      ),

                      const SizedBox(height: AppSpacing.xl),

                      // Goals & Dietary Strictness Card
                      _buildEditableSummaryCard(
                        title: 'Primary Goal & Strictness',
                        icon: Icons.flag_outlined,
                        onEdit: () => _editSection(3), showEdit: _isAuthenticated,
                        children: [
                          _infoRow('Primary Goal',
                              _profile?.effectiveGoal ?? 'Weight maintenance'),
                          if (_profile?.targetWeightKg != null)
                            _infoRow('Target Weight',
                                '${_profile!.targetWeightKg!.toStringAsFixed(1)} kg'),
                          if (_profile?.goalPace != null)
                            _infoRow('Progress Pace', _profile!.goalPace!),
                          _infoRow('Dietary Strictness',
                              _profile?.strictnessLabel ?? 'Balanced'),
                          if (_profile?.goalContext.isNotEmpty == true)
                            _infoRow('Context', _profile!.goalContext),
                        ],
                      ),

                      const SizedBox(height: AppSpacing.xxl),

                      // Settings
                      _buildSection(
                        title: 'Settings',
                        child: Column(
                          children: [
                            _buildSettingsTile(
                                Icons.notifications_outlined, 'Notifications',
                                () => _showComingSoon('Notifications Settings')),
                            _buildSettingsTile(
                                Icons.language_rounded, 'Language', 
                                () => _showComingSoon('Language Settings')),
                            _buildSettingsTile(
                                Icons.shield_outlined, 'Privacy', 
                                () => _showComingSoon('Privacy Policy')),
                            _buildSettingsTile(Icons.help_outline_rounded,
                                'Help & Support', 
                                () => _showComingSoon('Help & Support Center')),
                          ],
                        ),
                      ).animate(delay: 250.ms).fadeIn(duration: 400.ms),

                      const SizedBox(height: AppSpacing.xl),

                      // Sign Out
                      if (!_isAuthenticated)
                        SizedBox(width: double.infinity, child: FilledButton.icon(
                          onPressed: _signInToPersonalize,
                          icon: const Icon(Icons.login),
                          label: const Text('Sign in to personalize'),
                        )),
                      if (_isAuthenticated)
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: OutlinedButton.icon(
                          onPressed: _isSigningOut ? null : _signOut,
                          icon: _isSigningOut
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.error,
                                  ),
                                )
                              : const Icon(Icons.logout_rounded, size: 20),
                          label: Text(_isSigningOut ? 'Signing out…' : 'Sign Out',
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.error,
                            side: const BorderSide(
                                color: AppColors.error, width: 1.5),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.lg),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: TextButton.icon(
                          onPressed: () async {
                            await HistoryService.clearHistory();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Scan history cleared'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 20, color: AppColors.textSecondary),
                          label: const Text(
                            'Clear history',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  void _showComingSoon(String feature) {
    if (!mounted) return;
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: AppSpacing.xl),
              Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: AppColors.primary.withOpacity(0.1), shape: BoxShape.circle), child: const Icon(Icons.build_circle_outlined, size: 48, color: AppColors.primary)),
              const SizedBox(height: AppSpacing.lg),
              Text(feature, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
              const SizedBox(height: AppSpacing.sm),
              const Text('This feature is coming in a future update!', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
              const SizedBox(height: AppSpacing.xxl),
              SizedBox(width: double.infinity, height: 50, child: ElevatedButton(onPressed: () => Navigator.pop(ctx), style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.base))), child: const Text('Got it', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16)))),
            ],
          ),
        ),
      ),
    );
  }

  // ── Profile Card ───────────────────────────────────────────────
  Widget _buildProfileCard() {
    final email = _auth.currentUserEmail ?? 'Guest';
    final name = _profile?.name ?? 'User';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'U';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: AppGradients.scoreCard,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.glow,
      ),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withOpacity(0.3),
                width: 2,
              ),
            ),
            child: Center(
              child: Text(
                initial,
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            name,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            email,
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withOpacity(0.6),
            ),
          ),
          if (_profile != null) ...[
            const SizedBox(height: 4),
            // Age & Gender pill
            if (_profile!.age != null || _profile!.gender != null)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Text(
                  [
                    if (_profile!.age != null) '${_profile!.age} yrs',
                    if (_profile!.gender != null) _profile!.gender!,
                  ].join(' • '),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withOpacity(0.85),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildStat(
                  _profile?.weightKg != null
                      ? '${_profile!.weightKg!.toStringAsFixed(0)} kg'
                      : '–',
                  'Weight'),
              Container(
                  width: 1,
                  height: 30,
                  color: Colors.white.withOpacity(0.15)),
              _buildStat(
                  _profile?.heightCm != null
                      ? '${_profile!.heightCm!.toStringAsFixed(0)} cm'
                      : '–',
                  'Height'),
              Container(
                  width: 1,
                  height: 30,
                  color: Colors.white.withOpacity(0.15)),
              _buildStat(
                  _profile?.bmi != null
                      ? _profile!.bmi!.toStringAsFixed(1)
                      : '–',
                  'BMI'),
            ],
          ),
        ],
      ),
    );
  }

  // ── BMI Card ──────────────────────────────────────────────────
  Widget _buildBMICard(double bmi) {
    final label = UserProfileModel.getBMILabel(bmi);
    final color = _bmiColor(label);
    final progress = ((bmi - 10) / 30).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('📊 BMI Analysis',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary)),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            bmi.toStringAsFixed(1),
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 12),
          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: AppColors.divider,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text('Underweight',
                  style: TextStyle(fontSize: 10, color: AppColors.textHint)),
              Text('Normal',
                  style: TextStyle(fontSize: 10, color: AppColors.textHint)),
              Text('Overweight',
                  style: TextStyle(fontSize: 10, color: AppColors.textHint)),
              Text('Obese',
                  style: TextStyle(fontSize: 10, color: AppColors.textHint)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            ProfileCalculator.bmiExplanation(bmi),
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          if (_profile != null &&
              ProfileCalculator.estimateDailyEnergy(_profile!) != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(
                ProfileCalculator.estimateDailyEnergy(_profile!)!.note,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEditableSummaryCard({
    required String title,
    required IconData icon,
    required VoidCallback onEdit,
    required bool showEdit,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (showEdit) TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 14),
                label: const Text('Edit'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  Color _bmiColor(String label) {
    switch (label) {
      case 'Normal':
        return AppColors.success;
      case 'Overweight':
        return AppColors.warning;
      case 'Obese':
        return AppColors.error;
      default:
        return AppColors.primary;
    }
  }

  // ── Chips ─────────────────────────────────────────────────────
  Widget _buildConditionChip(String condition) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: AppGradients.primaryButton,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Text(
        condition,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildAllergenChip(String allergen) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.warning.withOpacity(0.08),
        borderRadius: BorderRadius.circular(AppRadius.full),
        border: Border.all(color: AppColors.warning.withOpacity(0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.warning_amber_rounded,
              size: 14, color: AppColors.warning),
          const SizedBox(width: 6),
          Text(
            allergen,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.warning,
            ),
          ),
        ],
      ),
    );
  }

  // ── Section ───────────────────────────────────────────────────
  Widget _buildSection({required String title, required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        child,
      ],
    );
  }

  Widget _buildStat(String value, String label) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.white.withOpacity(0.6),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsTile(
      IconData icon, String title, VoidCallback onTap) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.base),
        boxShadow: AppShadows.soft,
        border: Border.all(color: AppColors.border),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.06),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Icon(icon, color: AppColors.primary, size: 20),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
        ),
        trailing: const Icon(Icons.chevron_right_rounded,
            color: AppColors.textHint),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.base),
        ),
      ),
    );
  }
}

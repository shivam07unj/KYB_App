import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/user_profile_model.dart';
import '../../services/profile_calculator.dart';
import '../../services/user_profile_service.dart';
import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';

enum OnboardingMode { onboarding, editSection }

class OnboardingArgs {
  final OnboardingMode mode;
  final int editStep;
  final UserProfileModel? initialProfile;

  const OnboardingArgs({
    this.mode = OnboardingMode.onboarding,
    this.editStep = 0,
    this.initialProfile,
  });
}

class OnboardingScreen extends StatefulWidget {
  final OnboardingMode mode;
  final int editStep;
  final UserProfileModel? initialProfile;

  const OnboardingScreen({
    super.key,
    this.mode = OnboardingMode.onboarding,
    this.editStep = 0,
    this.initialProfile,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _profileService = UserProfileService();
  final PageController _pageController = PageController();
  int _currentStep = 0;
  bool _isSaving = false;
  bool _isLoadingInitial = false;
  String? _loadError;

  // ── Step 1: Physical Profile ──────────────────────────────────
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _weightController = TextEditingController();
  final _heightController = TextEditingController();
  final _targetWeightController = TextEditingController();
  String? _selectedGender;
  double? _liveBMI;

  // ── Step 2: Diet & Food Preferences ───────────────────────────
  static const List<String> _dietOptions = [
    'Vegetarian',
    'Vegan',
    'Eggetarian',
    'Non-vegetarian',
    'Pescatarian',
    'Jain',
    'Other',
  ];
  String _dietType = 'Vegetarian';

  static const List<String> _cuisineOptions = [
    'Indian',
    'Gujarati',
    'North Indian',
    'South Indian',
    'Continental',
    'Chinese',
    'Other',
  ];
  final Set<String> _preferredCuisines = {};

  static const List<Map<String, String>> _conditionOptions = [
    {'label': 'Diabetes', 'value': 'diabetes'},
    {'label': 'Hypertension', 'value': 'hypertension'},
    {'label': 'Heart Disease', 'value': 'heart disease'},
    {'label': 'Obesity', 'value': 'obesity'},
  ];
  final Set<String> _selectedConditions = {};

  final _allergyController = TextEditingController();
  final List<String> _allergies = [];
  static const List<String> _allergyQuickAdd = [
    'Peanuts',
    'Tree Nuts',
    'Milk',
    'Eggs',
    'Wheat',
    'Soy',
    'Fish',
    'Shellfish',
    'Sesame',
  ];

  final _intoleranceController = TextEditingController();
  final List<String> _foodIntolerances = [];
  static const List<String> _intoleranceQuickAdd = [
    'Lactose',
    'Gluten',
    'Fructose',
    'Caffeine',
    'Histamine',
  ];

  final _avoidController = TextEditingController();
  final List<String> _foodsToAvoid = [];
  static const List<String> _avoidQuickAdd = [
    'Refined sugar',
    'Palm oil',
    'MSG',
    'Artificial sweeteners',
    'Deep-fried foods',
  ];

  int _mealsPerDay = 3;
  static const List<String> _restrictionOptions = [
    'Low sodium',
    'Low sugar',
    'Dairy-free',
    'Gluten-free',
    'High protein',
    'Halal',
    'Kosher',
  ];
  final Set<String> _dietaryRestrictions = {};
  final _additionalPrefsController = TextEditingController();

  // ── Step 3: Activity & Lifestyle ──────────────────────────────
  static const List<Map<String, String>> _activityOptions = [
    {
      'title': 'Sedentary',
      'desc': 'Mostly desk work with minimal daily movement',
    },
    {
      'title': 'Lightly active',
      'desc': 'Light walking or 1–2 gentle workouts per week',
    },
    {
      'title': 'Moderately active',
      'desc': 'Regular exercise 3–5 days/week or active routine',
    },
    {
      'title': 'Very active',
      'desc': 'Daily intense training or physically demanding job',
    },
  ];
  String _activityLevel = 'Moderately active';

  static const List<String> _stepRanges = [
    'Under 2,000',
    '2,000–5,000',
    '5,000–8,000',
    '8,000–12,000',
    'Above 12,000',
  ];
  String _dailySteps = '5,000–8,000';

  int? _exerciseFrequency;
  static const List<String> _exerciseTypeOptions = [
    'Gym',
    'Walking',
    'Running',
    'Cycling',
    'Sports',
    'Yoga',
    'Other',
  ];
  final Set<String> _exerciseTypes = {};
  final _workoutDurationController = TextEditingController();
  static const List<String> _occupationOptions = [
    'Mostly sitting',
    'Mostly standing',
    'Physically active',
  ];
  String? _occupationActivity;
  final _sleepDurationController = TextEditingController();

  // ── Step 4: Goals & Dietary Strictness ────────────────────────
  static const List<Map<String, String>> _goalOptions = [
    {'title': 'Weight loss', 'desc': 'Gradual, sustainable fat loss'},
    {'title': 'Weight gain', 'desc': 'Steady, nourished weight gain'},
    {'title': 'Weight maintenance', 'desc': 'Stay balanced at current weight'},
    {'title': 'Muscle building', 'desc': 'Support strength & lean mass'},
    {'title': 'Improved nutrition', 'desc': 'Cleaner ingredients & micronutrients'},
    {'title': 'General fitness', 'desc': 'Everyday energy and wellness'},
  ];
  String _goalType = 'Weight maintenance';
  String? _goalPace;
  String? _weightGainFocus;
  String? _trainingExperience;
  final _goalContextController = TextEditingController();
  final Set<String> _fitnessPriorities = {};

  static const List<Map<String, String>> _strictnessOptions = [
    {
      'label': 'Flexible',
      'desc': 'Occasional deviations are acceptable',
    },
    {
      'label': 'Balanced',
      'desc': 'Generally follow recommendations',
    },
    {
      'label': 'Strict',
      'desc': 'Prefer consistent adherence',
    },
  ];
  String _strictnessLabel = 'Balanced';

  static const List<String> _steps = [
    'Physical Profile',
    'Diet & Preferences',
    'Activity & Lifestyle',
    'Goals & Strictness',
  ];

  bool get _isEditMode => widget.mode == OnboardingMode.editSection;

  @override
  void initState() {
    super.initState();
    if (_isEditMode) {
      _currentStep = widget.editStep.clamp(0, 3);
      if (_profileService.isAuthenticated) {
        _initEditMode();
      }
    } else {
      _initOnboardingMode();
    }
  }

  Future<void> _initEditMode() async {
    if (widget.initialProfile != null) {
      _populateFromProfile(widget.initialProfile!);
      return;
    }
    setState(() => _isLoadingInitial = true);
    try {
      final profile = await _profileService.getProfile(forceRefresh: true);
      if (mounted) {
        if (profile != null) {
          _populateFromProfile(profile);
        }
        setState(() => _isLoadingInitial = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingInitial = false;
          _loadError = 'Could not load your saved profile. Please try again.';
        });
      }
    }
  }

  Future<void> _initOnboardingMode() async {
    final draft = await _profileService.loadDraft();
    if (!mounted) return;
    if (draft != null) {
      _populateFromProfile(draft);
    } else {
      final existing = await _profileService.getProfile();
      if (mounted && existing != null) {
        _populateFromProfile(existing);
      }
    }
  }

  void _populateFromProfile(UserProfileModel p) {
    _nameController.text = p.name == 'User' ? '' : p.name;
    _ageController.text = p.age?.toString() ?? '';
    _selectedGender = p.gender;
    _weightController.text =
        p.weightKg != null ? _fmtNum(p.weightKg!) : '';
    _heightController.text =
        p.heightCm != null ? _fmtNum(p.heightCm!) : '';
    _targetWeightController.text =
        p.targetWeightKg != null ? _fmtNum(p.targetWeightKg!) : '';
    _liveBMI = p.computedBmi;

    if (p.dietType.isNotEmpty && _dietOptions.contains(p.dietType)) {
      _dietType = p.dietType;
    } else if (p.dietType.toLowerCase() != 'standard' &&
        p.dietType.isNotEmpty) {
      _dietType = p.dietType;
    }
    _preferredCuisines
      ..clear()
      ..addAll(p.preferredCuisines);
    _selectedConditions
      ..clear()
      ..addAll(p.healthConditions);
    _allergies
      ..clear()
      ..addAll(p.allergies);
    _foodIntolerances
      ..clear()
      ..addAll(p.foodIntolerances);
    _foodsToAvoid
      ..clear()
      ..addAll(p.foodsToAvoid);
    _mealsPerDay = p.mealsPerDay ?? 3;
    _dietaryRestrictions
      ..clear()
      ..addAll(p.dietaryRestrictions);
    _additionalPrefsController.text = p.additionalFoodPreferences;

    if (p.activityLevel != null && p.activityLevel!.isNotEmpty) {
      _activityLevel = p.activityLevel!;
    }
    if (p.dailySteps != null && p.dailySteps!.isNotEmpty) {
      _dailySteps = p.dailySteps!;
    }
    _exerciseFrequency = p.exerciseFrequency;
    _exerciseTypes
      ..clear()
      ..addAll(p.exerciseTypes);
    _workoutDurationController.text = p.workoutDurationMin?.toString() ?? '';
    _occupationActivity = p.occupationActivity;
    _sleepDurationController.text =
        p.sleepDurationHrs != null ? _fmtNum(p.sleepDurationHrs!) : '';

    final g = p.effectiveGoal;
    if (_goalOptions.any((o) => o['title'] == g)) {
      _goalType = g;
    }
    _goalPace = p.goalPace;
    _goalContextController.text = p.goalContext;
    if (_strictnessOptions.any((s) => s['label'] == p.strictnessLabel)) {
      _strictnessLabel = p.strictnessLabel;
    }
    setState(() {});
  }

  String _fmtNum(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    _ageController.dispose();
    _weightController.dispose();
    _heightController.dispose();
    _targetWeightController.dispose();
    _allergyController.dispose();
    _intoleranceController.dispose();
    _avoidController.dispose();
    _additionalPrefsController.dispose();
    _workoutDurationController.dispose();
    _sleepDurationController.dispose();
    _goalContextController.dispose();
    super.dispose();
  }

  void _updateBMI() {
    final w = double.tryParse(_weightController.text.trim());
    final h = double.tryParse(_heightController.text.trim());
    setState(() {
      _liveBMI = ProfileCalculator.calculateBmi(w, h);
    });
  }

  bool _validateStep1() {
    if (_nameController.text.trim().isEmpty) {
      _showError('Please enter your name');
      return false;
    }
    final age = int.tryParse(_ageController.text.trim());
    if (age == null || age < 5 || age > 120) {
      _showError('Please enter a valid age (5–120)');
      return false;
    }
    final h = double.tryParse(_heightController.text.trim());
    if (h == null || h < 50 || h > 270) {
      _showError('Please enter a valid height in cm (50–270)');
      return false;
    }
    final w = double.tryParse(_weightController.text.trim());
    if (w == null || w < 15 || w > 400) {
      _showError('Please enter a valid current weight in kg (15–400)');
      return false;
    }
    final twText = _targetWeightController.text.trim();
    if (twText.isNotEmpty) {
      final tw = double.tryParse(twText);
      if (tw == null || tw < 20 || tw > 400) {
        _showError('Target weight must be between 20 and 400 kg');
        return false;
      }
    }
    return true;
  }

  bool _validateStep3() {
    final durText = _workoutDurationController.text.trim();
    if (durText.isNotEmpty) {
      final d = int.tryParse(durText);
      if (d == null || d < 0 || d > 480) {
        _showError('Workout duration must be between 0 and 480 minutes');
        return false;
      }
    }
    final sleepText = _sleepDurationController.text.trim();
    if (sleepText.isNotEmpty) {
      final s = double.tryParse(sleepText);
      if (s == null || s < 1 || s > 24) {
        _showError('Sleep duration must be between 1 and 24 hours');
        return false;
      }
    }
    return true;
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: AppColors.error,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
    ));
  }

  UserProfileModel _buildModelFromForm({required bool completed}) {
    final w = double.tryParse(_weightController.text.trim());
    final h = double.tryParse(_heightController.text.trim());
    final tw = double.tryParse(_targetWeightController.text.trim());
    final bmi = ProfileCalculator.calculateBmi(w, h);

    final contextParts = <String>[];
    if (_goalType == 'Weight gain' && _weightGainFocus != null) {
      contextParts.add(_weightGainFocus!);
    }
    if (_goalType == 'Muscle building') {
      if (_trainingExperience != null) {
        contextParts.add('Experience: $_trainingExperience');
      }
      if (_fitnessPriorities.isNotEmpty) {
        contextParts.add('Priorities: ${_fitnessPriorities.join(', ')}');
      }
    }
    final rawCtx = _goalContextController.text.trim();
    if (rawCtx.isNotEmpty) contextParts.add(rawCtx);

    return UserProfileModel(
      name: _nameController.text.trim().isEmpty
          ? 'User'
          : _nameController.text.trim(),
      age: int.tryParse(_ageController.text.trim()),
      gender: _selectedGender,
      weightKg: w,
      heightCm: h,
      bmi: bmi,
      targetWeightKg: tw,
      dietType: _dietType,
      preferredCuisines: _preferredCuisines.toList(),
      healthConditions: _selectedConditions.toList(),
      allergies: List<String>.from(_allergies),
      foodIntolerances: List<String>.from(_foodIntolerances),
      foodsToAvoid: List<String>.from(_foodsToAvoid),
      mealsPerDay: _mealsPerDay,
      dietaryRestrictions: _dietaryRestrictions.toList(),
      additionalFoodPreferences: _additionalPrefsController.text.trim(),
      activityLevel: _activityLevel,
      dailySteps: _dailySteps,
      exerciseFrequency: _exerciseFrequency,
      exerciseTypes: _exerciseTypes.toList(),
      workoutDurationMin: int.tryParse(_workoutDurationController.text.trim()),
      occupationActivity: _occupationActivity,
      sleepDurationHrs: double.tryParse(_sleepDurationController.text.trim()),
      goal: _goalType,
      goalType: _goalType,
      goalPace: _goalPace,
      goalContext: contextParts.join(' • '),
      strictness: UserProfileModel.strictnessFromLabel(_strictnessLabel),
      strictnessLabel: _strictnessLabel,
      onboardingCompleted: completed,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  Future<void> _next() async {
    if (_currentStep == 0 && !_validateStep1()) return;
    if (_currentStep == 2 && !_validateStep3()) return;

    await _profileService.saveDraft(_buildModelFromForm(completed: false));

    if (_currentStep < 3) {
      setState(() => _currentStep++);
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    } else {
      await _finishOnboarding();
    }
  }

  void _back() {
    if (_currentStep > 0) {
      setState(() => _currentStep--);
      _pageController.previousPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _saveAndExitDraft() async {
    await _profileService.saveDraft(_buildModelFromForm(completed: false));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Progress saved. You can resume anytime.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _finishOnboarding() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final profile = _buildModelFromForm(completed: true);
      await _profileService.saveProfile(profile);
      await _profileService.clearDraft();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Personalization profile saved'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      } else {
        Navigator.of(context).pushReplacementNamed('/main');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        _showError('Could not save your profile: ${e.toString()}');
      }
    }
  }

  Future<void> _saveSectionEdit() async {
    if (_isSaving) return;
    if (!_profileService.isAuthenticated) {
      _showError('Please sign in to save profile changes.');
      return;
    }
    if (widget.editStep == 0 && !_validateStep1()) return;
    if (widget.editStep == 2 && !_validateStep3()) return;

    setState(() => _isSaving = true);
    try {
      await _profileService.patchProfile((current) {
        switch (widget.editStep) {
          case 0:
            final w = double.parse(_weightController.text.trim());
            final h = double.parse(_heightController.text.trim());
            final twText = _targetWeightController.text.trim();
            final tw = twText.isEmpty ? null : double.tryParse(twText);
            return current.copyWith(
              name: _nameController.text.trim(),
              age: int.parse(_ageController.text.trim()),
              gender: _selectedGender,
              weightKg: w,
              heightCm: h,
              bmi: ProfileCalculator.calculateBmi(w, h),
              targetWeightKg: tw,
              clearTargetWeight: twText.isEmpty,
            );
          case 1:
            return current.copyWith(
              dietType: _dietType,
              preferredCuisines: _preferredCuisines.toList(),
              healthConditions: _selectedConditions.toList(),
              allergies: List<String>.from(_allergies),
              foodIntolerances: List<String>.from(_foodIntolerances),
              foodsToAvoid: List<String>.from(_foodsToAvoid),
              mealsPerDay: _mealsPerDay,
              dietaryRestrictions: _dietaryRestrictions.toList(),
              additionalFoodPreferences: _additionalPrefsController.text.trim(),
            );
          case 2:
            final durText = _workoutDurationController.text.trim();
            final sleepText = _sleepDurationController.text.trim();
            return current.copyWith(
              activityLevel: _activityLevel,
              dailySteps: _dailySteps,
              exerciseFrequency: _exerciseFrequency,
              clearExerciseFrequency: _exerciseFrequency == null,
              exerciseTypes: _exerciseTypes.toList(),
              workoutDurationMin:
                  durText.isEmpty ? null : int.tryParse(durText),
              clearWorkoutDuration: durText.isEmpty,
              occupationActivity: _occupationActivity,
              clearOccupationActivity: _occupationActivity == null,
              sleepDurationHrs:
                  sleepText.isEmpty ? null : double.tryParse(sleepText),
              clearSleepDuration: sleepText.isEmpty,
            );
          case 3:
          default:
            final twText = _targetWeightController.text.trim();
            final tw = twText.isEmpty ? null : double.tryParse(twText);
            final built = _buildModelFromForm(completed: true);
            return current.copyWith(
              goal: _goalType,
              goalType: _goalType,
              goalPace: _goalPace,
              clearGoalPace: _goalPace == null,
              goalContext: built.goalContext,
              targetWeightKg: tw ?? current.targetWeightKg,
              strictness:
                  UserProfileModel.strictnessFromLabel(_strictnessLabel),
              strictnessLabel: _strictnessLabel,
            );
        }
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile updated successfully'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        _showError('Failed to save changes. Your input was preserved.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingInitial) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (_loadError != null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: const Text('Edit Profile')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_loadError!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _initEditMode,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_isEditMode) {
      if (!_profileService.isAuthenticated) {
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(title: const Text('Sign in required')),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline_rounded,
                      size: 48, color: AppColors.primary),
                  const SizedBox(height: 16),
                  const Text(
                    'Sign in to personalize your profile',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Guest users can explore Know Your Bite, but editing and saving profile settings requires an account.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pushReplacementNamed('/login'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Sign in to personalize'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return _buildEditSectionScaffold();
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl, AppSpacing.lg, AppSpacing.xl, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (_currentStep > 0)
                        GestureDetector(
                          onTap: _back,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.card,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: const Icon(Icons.arrow_back_ios_new_rounded,
                                size: 18, color: AppColors.textPrimary),
                          ),
                        ),
                      if (_currentStep > 0) const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Step ${_currentStep + 1} of 4 · ${_steps[_currentStep]}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _saveAndExitDraft,
                        child: const Text(
                          'Save draft',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: List.generate(4, (i) {
                      return Expanded(
                        child: Container(
                          height: 5,
                          margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                          decoration: BoxDecoration(
                            color: i <= _currentStep
                                ? AppColors.primary
                                : AppColors.border,
                            borderRadius:
                                BorderRadius.circular(AppRadius.full),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildStep1Physical(),
                  _buildStep2Diet(),
                  _buildStep3Activity(),
                  _buildStep4Goals(includeSummary: true),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl, AppSpacing.sm, AppSpacing.xl, AppSpacing.lg),
              child: SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _next,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : Text(
                          _currentStep < 3
                              ? 'Continue to ${_steps[_currentStep + 1]}'
                              : 'Complete Personalization',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditSectionScaffold() {
    final stepTitle = _steps[widget.editStep.clamp(0, 3)];
    Widget body;
    switch (widget.editStep) {
      case 0:
        body = _buildStep1Physical();
        break;
      case 1:
        body = _buildStep2Diet();
        break;
      case 2:
        body = _buildStep3Activity();
        break;
      case 3:
      default:
        body = _buildStep4Goals(includeSummary: false);
        break;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(false),
        ),
        title: Text(
          'Edit $stepTitle',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(child: body),
          Container(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl, AppSpacing.sm, AppSpacing.xl, AppSpacing.lg),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isSaving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _saveSectionEdit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'Save Changes',
                            style: TextStyle(fontWeight: FontWeight.w700),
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

  // ── STEP 1: PHYSICAL PROFILE ───────────────────────────────────
  Widget _buildStep1Physical() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Physical Profile',
              'Used for personalized nutrition context and automatic BMI calculation.'),
          const SizedBox(height: AppSpacing.lg),
          _inputField(
            controller: _nameController,
            label: 'Your Name',
            hint: 'e.g. Aarav Patel',
            icon: Icons.person_outline_rounded,
          ),
          const SizedBox(height: AppSpacing.base),
          Row(
            children: [
              Expanded(
                child: _inputField(
                  controller: _ageController,
                  label: 'Age (years)',
                  hint: '25',
                  icon: Icons.cake_outlined,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _genderDropdown(),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          Row(
            children: [
              Expanded(
                child: _inputField(
                  controller: _heightController,
                  label: 'Height (cm)',
                  hint: '170',
                  icon: Icons.height_rounded,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => _updateBMI(),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _inputField(
                  controller: _weightController,
                  label: 'Current Weight (kg)',
                  hint: '68',
                  icon: Icons.monitor_weight_outlined,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => _updateBMI(),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          _inputField(
            controller: _targetWeightController,
            label: 'Target Weight (kg, optional)',
            hint: 'e.g. 64',
            icon: Icons.flag_outlined,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_liveBMI != null && _liveBMI! > 0) _buildBmiPreviewCard(_liveBMI!),
        ],
      ),
    );
  }

  Widget _buildBmiPreviewCard(double bmi) {
    final category = ProfileCalculator.bmiCategory(bmi);
    final explanation = ProfileCalculator.bmiExplanation(bmi);
    final Color badgeColor = category == 'Normal'
        ? AppColors.success
        : (category == 'Overweight' || category == 'Underweight'
            ? AppColors.warning
            : AppColors.error);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.base),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.base),
        border: Border.all(color: badgeColor.withValues(alpha: 0.35)),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Calculated BMI',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Text(
                  category,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            bmi.toStringAsFixed(1),
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: badgeColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            explanation,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  // ── STEP 2: DIET & FOOD PREFERENCES ────────────────────────────
  Widget _buildStep2Diet() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Diet & Food Preferences',
              'Tell us your diet style, cuisines, allergies, intolerances, and foods to avoid.'),
          const SizedBox(height: AppSpacing.lg),
          _subLabel('Diet Type'),
          _singleChoiceChips(
            options: _dietOptions,
            selected: _dietType,
            onSelect: (val) => setState(() => _dietType = val),
          ),
          const SizedBox(height: AppSpacing.lg),
          _subLabel('Preferred Cuisines (multi-select)'),
          _multiChoiceChips(
            options: _cuisineOptions,
            selected: _preferredCuisines,
            onToggle: (val) => setState(() {
              if (_preferredCuisines.contains(val)) {
                _preferredCuisines.remove(val);
              } else {
                _preferredCuisines.add(val);
              }
            }),
          ),
          const SizedBox(height: AppSpacing.lg),
          _subLabel('Health Conditions (optional)'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _conditionOptions.map((c) {
              final val = c['value']!;
              final sel = _selectedConditions.contains(val);
              return FilterChip(
                label: Text(c['label']!),
                selected: sel,
                selectedColor: AppColors.primary.withValues(alpha: 0.15),
                checkmarkColor: AppColors.primary,
                onSelected: (on) => setState(() {
                  if (on) {
                    _selectedConditions.add(val);
                  } else {
                    _selectedConditions.remove(val);
                  }
                }),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
          _tagEditor(
            title: 'Food Allergies (strict medical avoidance)',
            subtitle:
                'Allergens trigger an Avoid alert whenever detected in a product or meal.',
            controller: _allergyController,
            hint: 'Add an allergy (e.g. Mustard)',
            items: _allergies,
            quickAdd: _allergyQuickAdd,
            chipColor: AppColors.error,
          ),
          const SizedBox(height: AppSpacing.lg),
          _tagEditor(
            title: 'Food Intolerances (digestive sensitivities)',
            subtitle:
                'Separate from allergies (e.g. Lactose, Gluten sensitivity).',
            controller: _intoleranceController,
            hint: 'Add an intolerance',
            items: _foodIntolerances,
            quickAdd: _intoleranceQuickAdd,
            chipColor: AppColors.warning,
          ),
          const SizedBox(height: AppSpacing.lg),
          _tagEditor(
            title: 'Foods to Avoid (personal preferences)',
            subtitle: 'Ingredients or foods you prefer to skip.',
            controller: _avoidController,
            hint: 'Add food or ingredient to avoid',
            items: _foodsToAvoid,
            quickAdd: _avoidQuickAdd,
            chipColor: AppColors.textSecondary,
          ),
          const SizedBox(height: AppSpacing.lg),
          _subLabel('Meals per Day'),
          Wrap(
            spacing: 8,
            children: [2, 3, 4, 5, 6].map((m) {
              final sel = _mealsPerDay == m;
              return ChoiceChip(
                label: Text('$m meals'),
                selected: sel,
                selectedColor: AppColors.primary.withValues(alpha: 0.15),
                onSelected: (_) => setState(() => _mealsPerDay = m),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
          _subLabel('Dietary Restrictions (optional)'),
          _multiChoiceChips(
            options: _restrictionOptions,
            selected: _dietaryRestrictions,
            onToggle: (val) => setState(() {
              if (_dietaryRestrictions.contains(val)) {
                _dietaryRestrictions.remove(val);
              } else {
                _dietaryRestrictions.add(val);
              }
            }),
          ),
          const SizedBox(height: AppSpacing.lg),
          _inputField(
            controller: _additionalPrefsController,
            label: 'Additional Food Preferences (optional)',
            hint: 'e.g. Prefer home-cooked meals, low spice',
            icon: Icons.notes_rounded,
          ),
        ],
      ),
    );
  }

  // ── STEP 3: ACTIVITY & LIFESTYLE ──────────────────────────────
  Widget _buildStep3Activity() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Activity & Lifestyle',
              'Provides context for estimated daily energy needs. Optional fields can be skipped.'),
          const SizedBox(height: AppSpacing.lg),
          _subLabel('Overall Activity Level'),
          ..._activityOptions.map((opt) {
            final title = opt['title']!;
            final selected = _activityLevel == title;
            return _selectionCard(
              title: title,
              subtitle: opt['desc']!,
              selected: selected,
              onTap: () => setState(() => _activityLevel = title),
            );
          }),
          const SizedBox(height: AppSpacing.lg),
          _subLabel('Average Daily Steps'),
          _singleChoiceChips(
            options: _stepRanges,
            selected: _dailySteps,
            onSelect: (val) => setState(() => _dailySteps = val),
          ),
          const SizedBox(height: AppSpacing.lg),
          _subLabel('Exercise Frequency per Week (optional)'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [0, 1, 2, 3, 4, 5, 6, 7].map((d) {
              final sel = _exerciseFrequency == d;
              return ChoiceChip(
                label: Text(d == 0 ? 'None' : '$d days'),
                selected: sel,
                selectedColor: AppColors.primary.withValues(alpha: 0.15),
                onSelected: (_) => setState(() {
                  _exerciseFrequency = sel ? null : d;
                }),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
          _subLabel('Exercise Types (optional, multi-select)'),
          _multiChoiceChips(
            options: _exerciseTypeOptions,
            selected: _exerciseTypes,
            onToggle: (val) => setState(() {
              if (_exerciseTypes.contains(val)) {
                _exerciseTypes.remove(val);
              } else {
                _exerciseTypes.add(val);
              }
            }),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: _inputField(
                  controller: _workoutDurationController,
                  label: 'Workout Duration (min, opt.)',
                  hint: 'e.g. 45',
                  icon: Icons.timer_outlined,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _inputField(
                  controller: _sleepDurationController,
                  label: 'Avg Sleep (hrs, opt.)',
                  hint: 'e.g. 7.5',
                  icon: Icons.bedtime_outlined,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _subLabel('Occupation Activity (optional)'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _occupationOptions.map((occ) {
              final sel = _occupationActivity == occ;
              return ChoiceChip(
                label: Text(occ),
                selected: sel,
                selectedColor: AppColors.primary.withValues(alpha: 0.15),
                onSelected: (_) => setState(() {
                  _occupationActivity = sel ? null : occ;
                }),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ── STEP 4: GOALS & STRICTNESS ─────────────────────────────────
  Widget _buildStep4Goals({required bool includeSummary}) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Goals & Dietary Strictness',
              'Choose your own primary goal. BMI provides context only and never overrides your choice.'),
          const SizedBox(height: AppSpacing.lg),
          _subLabel('Primary Goal'),
          ..._goalOptions.map((g) {
            final title = g['title']!;
            return _selectionCard(
              title: title,
              subtitle: g['desc']!,
              selected: _goalType == title,
              onTap: () => setState(() => _goalType = title),
            );
          }),

          // Dynamic goal-specific follow-up questions
          if (_goalType == 'Weight loss') ...[
            const SizedBox(height: AppSpacing.md),
            _subLabel('Weight Loss Details'),
            _inputField(
              controller: _targetWeightController,
              label: 'Target Weight (kg, optional)',
              hint: 'e.g. 64',
              icon: Icons.flag_outlined,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: AppSpacing.md),
            _subLabel('Preferred Progress Pace'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ['Gradual', 'Balanced', 'Steady'].map((pace) {
                return ChoiceChip(
                  label: Text(pace),
                  selected: _goalPace == pace,
                  selectedColor: AppColors.primary.withValues(alpha: 0.15),
                  onSelected: (_) => setState(() => _goalPace = pace),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.md),
            _inputField(
              controller: _goalContextController,
              label: 'Additional Context (optional)',
              hint: 'e.g. Prefer sustainable home meals',
              icon: Icons.notes_rounded,
            ),
          ] else if (_goalType == 'Weight gain') ...[
            const SizedBox(height: AppSpacing.md),
            _subLabel('Weight Gain Details'),
            _inputField(
              controller: _targetWeightController,
              label: 'Target Weight (kg, optional)',
              hint: 'e.g. 72',
              icon: Icons.flag_outlined,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: AppSpacing.md),
            _subLabel('Weight Gain Focus'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ['General weight gain', 'Muscle-focused weight gain']
                  .map((focus) {
                return ChoiceChip(
                  label: Text(focus),
                  selected: _weightGainFocus == focus,
                  selectedColor: AppColors.primary.withValues(alpha: 0.15),
                  onSelected: (_) => setState(() => _weightGainFocus = focus),
                );
              }).toList(),
            ),
          ] else if (_goalType == 'Muscle building') ...[
            const SizedBox(height: AppSpacing.md),
            _subLabel('Training Experience'),
            Wrap(
              spacing: 8,
              children: ['Beginner', 'Intermediate', 'Advanced'].map((exp) {
                return ChoiceChip(
                  label: Text(exp),
                  selected: _trainingExperience == exp,
                  selectedColor: AppColors.primary.withValues(alpha: 0.15),
                  onSelected: (_) => setState(() => _trainingExperience = exp),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.md),
            _subLabel('Fitness Priorities'),
            _multiChoiceChips(
              options: const ['Strength', 'Hypertrophy', 'Endurance', 'Recovery'],
              selected: _fitnessPriorities,
              onToggle: (val) => setState(() {
                if (_fitnessPriorities.contains(val)) {
                  _fitnessPriorities.remove(val);
                } else {
                  _fitnessPriorities.add(val);
                }
              }),
            ),
          ],

          const SizedBox(height: AppSpacing.lg),
          _subLabel('Dietary Strictness'),
          ..._strictnessOptions.map((s) {
            final label = s['label']!;
            return _selectionCard(
              title: label,
              subtitle: s['desc']!,
              selected: _strictnessLabel == label,
              onTap: () => setState(() => _strictnessLabel = label),
            );
          }),

          if (includeSummary) ...[
            const SizedBox(height: AppSpacing.lg),
            _buildFinalSummaryCard(),
          ],
        ],
      ),
    );
  }

  Widget _buildFinalSummaryCard() {
    final w = double.tryParse(_weightController.text.trim());
    final h = double.tryParse(_heightController.text.trim());
    final bmi = ProfileCalculator.calculateBmi(w, h);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.base),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.base),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Profile Summary Before Saving',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Name: ${_nameController.text.trim().isEmpty ? '—' : _nameController.text.trim()} • '
            'Age: ${_ageController.text.trim().isEmpty ? '—' : _ageController.text.trim()}',
            style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
          ),
          if (bmi != null)
            Text(
              'BMI: ${bmi.toStringAsFixed(1)} (${ProfileCalculator.bmiCategory(bmi)})',
              style:
                  const TextStyle(fontSize: 13, color: AppColors.textPrimary),
            ),
          Text(
            'Diet: $_dietType • Meals/day: $_mealsPerDay',
            style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
          ),
          if (_allergies.isNotEmpty)
            Text(
              'Allergies: ${_allergies.join(', ')}',
              style: const TextStyle(fontSize: 13, color: AppColors.error),
            ),
          if (_foodIntolerances.isNotEmpty)
            Text(
              'Intolerances: ${_foodIntolerances.join(', ')}',
              style: const TextStyle(fontSize: 13, color: AppColors.warning),
            ),
          Text(
            'Activity: $_activityLevel • Steps: $_dailySteps',
            style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
          ),
          Text(
            'Goal: $_goalType • Strictness: $_strictnessLabel',
            style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
          ),
        ],
      ),
    );
  }

  // ── SHARED UI HELPERS ──────────────────────────────────────────
  Widget _sectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _subLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _inputField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 20, color: AppColors.primary),
        filled: true,
        fillColor: AppColors.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.border),
        ),
      ),
    );
  }

  Widget _genderDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedGender,
      decoration: InputDecoration(
        labelText: 'Gender',
        filled: true,
        fillColor: AppColors.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.border),
        ),
      ),
      items: const ['Male', 'Female', 'Other', 'Prefer not to say']
          .map((g) => DropdownMenuItem(value: g, child: Text(g)))
          .toList(),
      onChanged: (v) => setState(() => _selectedGender = v),
    );
  }

  Widget _singleChoiceChips({
    required List<String> options,
    required String selected,
    required ValueChanged<String> onSelect,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((opt) {
        final isSel = selected == opt;
        return ChoiceChip(
          label: Text(opt),
          selected: isSel,
          selectedColor: AppColors.primary.withValues(alpha: 0.15),
          onSelected: (_) => onSelect(opt),
        );
      }).toList(),
    );
  }

  Widget _multiChoiceChips({
    required List<String> options,
    required Set<String> selected,
    required ValueChanged<String> onToggle,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((opt) {
        final isSel = selected.contains(opt);
        return FilterChip(
          label: Text(opt),
          selected: isSel,
          selectedColor: AppColors.primary.withValues(alpha: 0.15),
          checkmarkColor: AppColors.primary,
          onSelected: (_) => onToggle(opt),
        );
      }).toList(),
    );
  }

  Widget _selectionCard({
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.08)
              : AppColors.card,
          borderRadius: BorderRadius.circular(AppRadius.base),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? AppColors.primary : AppColors.textHint,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tagEditor({
    required String title,
    required String subtitle,
    required TextEditingController controller,
    required String hint,
    required List<String> items,
    required List<String> quickAdd,
    required Color chipColor,
  }) {
    void addTag(String raw) {
      final t = raw.trim();
      if (t.isEmpty) return;
      if (!items.any((e) => e.toLowerCase() == t.toLowerCase())) {
        setState(() => items.add(t));
      }
      controller.clear();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _subLabel(title),
        Text(
          subtitle,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                onSubmitted: addTag,
                decoration: InputDecoration(
                  hintText: hint,
                  filled: true,
                  fillColor: AppColors.card,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () => addTag(controller.text),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size(56, 44),
              ),
              child: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: quickAdd.map((q) {
            final added =
                items.any((e) => e.toLowerCase() == q.toLowerCase());
            return ActionChip(
              label: Text(added ? '✓ $q' : '+ $q'),
              backgroundColor: added
                  ? chipColor.withValues(alpha: 0.12)
                  : AppColors.background,
              onPressed: () {
                setState(() {
                  if (added) {
                    items.removeWhere(
                        (e) => e.toLowerCase() == q.toLowerCase());
                  } else {
                    items.add(q);
                  }
                });
              },
            );
          }).toList(),
        ),
        if (items.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: items
                .map((item) => InputChip(
                      label: Text(item),
                      labelStyle: TextStyle(
                        color: chipColor,
                        fontWeight: FontWeight.w600,
                      ),
                      backgroundColor: chipColor.withValues(alpha: 0.08),
                      onDeleted: () => setState(() => items.remove(item)),
                    ))
                .toList(),
          ),
        ],
      ],
    );
  }
}

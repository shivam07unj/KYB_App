import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../models/user_profile_model.dart';
import '../../services/user_profile_service.dart';
import '../../theme/app_theme.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  final PageController _pageController = PageController();
  int _currentStep = 0;
  bool _isSaving = false;

  // ── Step 1: Body Stats ────────────────────────────────────────
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _weightController = TextEditingController();
  final _heightController = TextEditingController();
  String? _selectedGender;
  double? _liveBMI;

  // ── Step 2: Health Conditions ─────────────────────────────────
  final List<Map<String, dynamic>> _conditionOptions = [
    {'label': 'Diabetes', 'icon': '🩸', 'value': 'diabetes'},
    {'label': 'Hypertension', 'icon': '❤️', 'value': 'hypertension'},
    {'label': 'Heart Disease', 'icon': '💓', 'value': 'heart disease'},
    {'label': 'Obesity', 'icon': '⚖️', 'value': 'obesity'},
    {'label': 'Lactose Intolerance', 'icon': '🥛', 'value': 'lactose intolerance'},
    {'label': 'Gluten Allergy', 'icon': '🌾', 'value': 'gluten allergy'},
    {'label': 'None', 'icon': '✅', 'value': '__none__'},
  ];
  final Set<String> _selectedConditions = {};

  // ── Step 3: Allergies ─────────────────────────────────────────
  final _allergyController = TextEditingController();
  final List<String> _allergies = [];
  final List<String> _allergyQuickAdd = [
    'Peanuts', 'Tree Nuts', 'Milk', 'Eggs',
    'Wheat', 'Soy', 'Fish', 'Shellfish',
  ];

  final _steps = ['Body Stats', 'Health Conditions', 'Allergies'];

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    _ageController.dispose();
    _weightController.dispose();
    _heightController.dispose();
    _allergyController.dispose();
    super.dispose();
  }

  // ── BMI Live Calc ─────────────────────────────────────────────
  void _updateBMI() {
    final w = double.tryParse(_weightController.text);
    final h = double.tryParse(_heightController.text);
    if (w != null && h != null && h > 0) {
      setState(() {
        _liveBMI = UserProfileModel.calculateBMI(w, h);
      });
    } else {
      setState(() => _liveBMI = null);
    }
  }

  // ── Navigation ────────────────────────────────────────────────
  void _next() {
    if (_currentStep == 0 && !_validateStep1()) return;
    if (_currentStep < 2) {
      setState(() => _currentStep++);
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    } else {
      _finish();
    }
  }

  void _back() {
    if (_currentStep > 0) {
      setState(() => _currentStep--);
      _pageController.previousPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    }
  }

  bool _validateStep1() {
    if (_nameController.text.trim().isEmpty) {
      _showError('Please enter your name');
      return false;
    }
    final age = int.tryParse(_ageController.text);
    if (age == null || age < 1 || age > 120) {
      _showError('Please enter a valid age');
      return false;
    }
    final w = double.tryParse(_weightController.text);
    if (w == null || w < 10 || w > 500) {
      _showError('Please enter a valid weight (kg)');
      return false;
    }
    final h = double.tryParse(_heightController.text);
    if (h == null || h < 50 || h > 300) {
      _showError('Please enter a valid height (cm)');
      return false;
    }
    return true;
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: AppColors.error,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md)),
    ));
  }

  // ── Save & Complete ────────────────────────────────────────────
  Future<void> _finish() async {
    setState(() => _isSaving = true);

    final w = double.parse(_weightController.text);
    final h = double.parse(_heightController.text);
    final bmi = UserProfileModel.calculateBMI(w, h);

    final conditions = _selectedConditions
        .where((c) => c != '__none__')
        .toList();

    final profile = UserProfileModel(
      name: _nameController.text.trim(),
      age: int.tryParse(_ageController.text),
      gender: _selectedGender,
      weightKg: w,
      heightCm: h,
      bmi: double.parse(bmi.toStringAsFixed(1)),
      healthConditions: conditions,
      allergies: List.from(_allergies),
    );

    try {
      await UserProfileService().saveProfile(profile);
      if (mounted) {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(true);
        } else {
          Navigator.of(context).pushReplacementNamed('/main');
        }
      }
    } catch (e, stack) {
      debugPrint('SAVE PROFILE ERROR: $e\n$stack');
      setState(() => _isSaving = false);
      _showError('Failed to save profile: $e');
    }
  }

  // ── Build ─────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppGradients.subtleBackground),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              _buildStepIndicator(),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildStep1(),
                    _buildStep2(),
                    _buildStep3(),
                  ],
                ),
              ),
              _buildBottomBar(),
            ],
          ),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      child: Row(
        children: [
          if (_currentStep > 0)
            GestureDetector(
              onTap: _back,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppColors.border),
                  boxShadow: AppShadows.soft,
                ),
                child: const Icon(Icons.arrow_back_ios_new,
                    size: 16, color: AppColors.textPrimary),
              ),
            ),
          const Spacer(),
          TextButton(
            onPressed: () =>
                Navigator.of(context).pushReplacementNamed('/main'),
            child: Text(
              'Skip',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Step Indicator ────────────────────────────────────────────
  Widget _buildStepIndicator() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step ${_currentStep + 1} of ${_steps.length}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: List.generate(_steps.length, (i) {
              final isActive = i <= _currentStep;
              return Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: EdgeInsets.only(right: i < _steps.length - 1 ? 6 : 0),
                  height: 5,
                  decoration: BoxDecoration(
                    gradient: isActive ? AppGradients.primaryButton : null,
                    color: isActive ? null : AppColors.divider,
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 16),
          Text(
            _steps[_currentStep],
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
              letterSpacing: -0.5,
            ),
          ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.1, end: 0),
          const SizedBox(height: 4),
          Text(
            _stepSubtitles[_currentStep],
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  final List<String> _stepSubtitles = [
    'Help us personalize your experience',
    'Select all that apply to you',
    'We\'ll warn you if a product contains these',
  ];

  // ── Step 1: Body Stats ─────────────────────────────────────────
  Widget _buildStep1() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInputField(
            label: 'Full Name',
            controller: _nameController,
            icon: Icons.person_outline,
            hint: 'Enter your name',
          ),
          const SizedBox(height: 16),
          _buildInputField(
            label: 'Age',
            controller: _ageController,
            icon: Icons.cake_outlined,
            hint: 'e.g. 25',
            inputType: TextInputType.number,
          ),
          const SizedBox(height: 16),
          // Gender chips
          const Text('Gender',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary)),
          const SizedBox(height: 10),
          Row(
            children: ['Male', 'Female', 'Other'].map((g) {
              final isSelected = _selectedGender == g;
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: GestureDetector(
                  onTap: () => setState(() => _selectedGender = g),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 22, vertical: 12),
                    decoration: BoxDecoration(
                      gradient: isSelected ? AppGradients.primaryButton : null,
                      color: isSelected ? null : Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.full),
                      border: Border.all(
                        color: isSelected
                            ? Colors.transparent
                            : AppColors.divider,
                        width: 1.5,
                      ),
                      boxShadow: isSelected ? AppShadows.glow : AppShadows.soft,
                    ),
                    child: Text(
                      g,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isSelected ? Colors.white : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildInputField(
                  label: 'Weight (kg)',
                  controller: _weightController,
                  icon: Icons.monitor_weight_outlined,
                  hint: 'e.g. 70',
                  inputType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => _updateBMI(),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildInputField(
                  label: 'Height (cm)',
                  controller: _heightController,
                  icon: Icons.height_rounded,
                  hint: 'e.g. 170',
                  inputType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => _updateBMI(),
                ),
              ),
            ],
          ),
          if (_liveBMI != null) ...[
            const SizedBox(height: 20),
            _buildBMIPreview(_liveBMI!),
          ],
        ],
      ),
    );
  }

  Widget _buildBMIPreview(double bmi) {
    final label = UserProfileModel.getBMILabel(bmi);
    final color = _bmiColor(label);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                _bmiEmoji(label),
                style: const TextStyle(fontSize: 22),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'BMI: ${bmi.toStringAsFixed(1)}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: color.withOpacity(0.8),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(duration: 300.ms).scale(
        begin: const Offset(0.95, 0.95), end: const Offset(1, 1));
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

  String _bmiEmoji(String label) {
    switch (label) {
      case 'Normal':
        return '✅';
      case 'Overweight':
        return '⚠️';
      case 'Obese':
        return '🔴';
      default:
        return '📊';
    }
  }

  // ── Step 2: Health Conditions ─────────────────────────────────
  Widget _buildStep2() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: _conditionOptions.map((option) {
          final value = option['value'] as String;
          final isNone = value == '__none__';
          final isSelected = _selectedConditions.contains(value);
          return GestureDetector(
            onTap: () {
              setState(() {
                if (isNone) {
                  _selectedConditions.clear();
                  _selectedConditions.add('__none__');
                } else {
                  _selectedConditions.remove('__none__');
                  if (isSelected) {
                    _selectedConditions.remove(value);
                  } else {
                    _selectedConditions.add(value);
                  }
                }
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                gradient: isSelected ? AppGradients.primaryButton : null,
                color: isSelected ? null : Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: isSelected ? Colors.transparent : AppColors.divider,
                  width: 1.5,
                ),
                boxShadow: isSelected ? AppShadows.glow : AppShadows.soft,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(option['icon'] as String,
                      style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 10),
                  Text(
                    option['label'] as String,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? Colors.white
                          : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Step 3: Allergies ─────────────────────────────────────────
  Widget _buildStep3() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Quick-add suggestions
          const Text(
            'Quick add',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _allergyQuickAdd.map((a) {
              final lower = a.toLowerCase();
              final added = _allergies.contains(lower);
              return GestureDetector(
                onTap: () {
                  setState(() {
                    if (added) {
                      _allergies.remove(lower);
                    } else {
                      _allergies.add(lower);
                    }
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: added ? AppGradients.primaryButton : null,
                    color: added ? null : Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                    border: Border.all(
                      color: added ? Colors.transparent : AppColors.divider,
                    ),
                    boxShadow: added ? AppShadows.glow : AppShadows.soft,
                  ),
                  child: Text(
                    a,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: added ? Colors.white : AppColors.textSecondary,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),
          // Custom allergy input
          const Text(
            'Add custom allergy',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _allergyController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    hintText: 'e.g. Sesame, Mustard…',
                    prefixIcon: const Icon(Icons.add_circle_outline,
                        size: 20, color: AppColors.textHint),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide:
                          BorderSide(color: AppColors.divider.withOpacity(0.5)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide:
                          BorderSide(color: AppColors.divider.withOpacity(0.5)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide:
                          const BorderSide(color: AppColors.primary, width: 2),
                    ),
                  ),
                  onSubmitted: _addCustomAllergy,
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: () => _addCustomAllergy(_allergyController.text),
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    gradient: AppGradients.primaryButton,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    boxShadow: AppShadows.glow,
                  ),
                  child: const Icon(Icons.add, color: Colors.white),
                ),
              ),
            ],
          ),
          // Added allergies list
          if (_allergies.isNotEmpty) ...[
            const SizedBox(height: 24),
            const Text(
              'Your allergies',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _allergies.map((allergy) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.error.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(AppRadius.full),
                    border: Border.all(
                        color: AppColors.error.withOpacity(0.2)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.warning_amber_rounded,
                          size: 14, color: AppColors.error),
                      const SizedBox(width: 6),
                      Text(
                        allergy,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.error,
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () =>
                            setState(() => _allergies.remove(allergy)),
                        child: const Icon(Icons.close_rounded,
                            size: 14, color: AppColors.error),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          if (_allergies.isEmpty) ...[
            const SizedBox(height: 24),
            Center(
              child: Column(
                children: [
                  Text('🎉', style: TextStyle(fontSize: 40)),
                  const SizedBox(height: 8),
                  const Text(
                    'No allergies? Great!',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _addCustomAllergy(String text) {
    final trimmed = text.trim().toLowerCase();
    if (trimmed.isEmpty || _allergies.contains(trimmed)) {
      _allergyController.clear();
      return;
    }
    setState(() {
      _allergies.add(trimmed);
      _allergyController.clear();
    });
  }

  // ── Bottom Bar ────────────────────────────────────────────────
  Widget _buildBottomBar() {
    final isLast = _currentStep == 2;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: AppGradients.primaryButton,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            boxShadow: AppShadows.glow,
          ),
          child: ElevatedButton(
            onPressed: _isSaving ? null : _next,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
            ),
            child: _isSaving
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation(Colors.white),
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        isLast ? 'Complete Setup' : 'Continue',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        isLast
                            ? Icons.check_circle_outline
                            : Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  // ── Input Field Helper ────────────────────────────────────────
  Widget _buildInputField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    required String hint,
    TextInputType inputType = TextInputType.text,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: inputType,
          onChanged: onChanged,
          inputFormatters: inputType == TextInputType.number ||
                  inputType ==
                      const TextInputType.numberWithOptions(decimal: true)
              ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]
              : null,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, size: 20, color: AppColors.textHint),
            filled: true,
            fillColor: Colors.white,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide:
                  BorderSide(color: AppColors.divider.withOpacity(0.5)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide:
                  BorderSide(color: AppColors.divider.withOpacity(0.5)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide:
                  const BorderSide(color: AppColors.primary, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}

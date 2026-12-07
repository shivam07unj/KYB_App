class UserProfileModel {
  final String id; // Supabase auth user id
  final String name;
  final String email;
  final String avatarUrl;
  final String dietType;
  final List<String> healthConditions;
  final List<String> allergies;
  final String goal;
  final int strictness;

  // Step 1: Physical Profile
  final int? age;
  final String? gender; // 'Male' | 'Female' | 'Other' | 'Prefer not to say'
  final double? weightKg;
  final double? heightCm;
  final double? bmi;
  final double? targetWeightKg;

  // Step 2: Diet & Food Preferences
  final List<String> preferredCuisines;
  final List<String> foodIntolerances;
  final List<String> foodsToAvoid;
  final int? mealsPerDay;
  final List<String> dietaryRestrictions;
  final String additionalFoodPreferences;

  // Step 3: Activity & Lifestyle
  final String? activityLevel;
  final String? dailySteps;
  final int? exerciseFrequency;
  final List<String> exerciseTypes;
  final int? workoutDurationMin;
  final String? occupationActivity;
  final double? sleepDurationHrs;

  // Step 4: Goals & Dietary Strictness
  final String? goalType;
  final String? goalPace;
  final String goalContext;
  final String strictnessLabel;

  // State & Metadata
  final bool onboardingCompleted;
  final DateTime? updatedAt;

  UserProfileModel({
    this.id = '',
    this.name = 'User',
    this.email = '',
    this.avatarUrl = '',
    this.dietType = 'Standard',
    this.healthConditions = const [],
    this.allergies = const [],
    this.goal = 'Maintain health',
    this.strictness = 50,
    this.age,
    this.gender,
    this.weightKg,
    this.heightCm,
    this.bmi,
    this.targetWeightKg,
    this.preferredCuisines = const [],
    this.foodIntolerances = const [],
    this.foodsToAvoid = const [],
    this.mealsPerDay,
    this.dietaryRestrictions = const [],
    this.additionalFoodPreferences = '',
    this.activityLevel,
    this.dailySteps,
    this.exerciseFrequency,
    this.exerciseTypes = const [],
    this.workoutDurationMin,
    this.occupationActivity,
    this.sleepDurationHrs,
    this.goalType,
    this.goalPace,
    this.goalContext = '',
    this.strictnessLabel = 'Balanced',
    this.onboardingCompleted = false,
    this.updatedAt,
  });

  // ── BMI & Strictness Helpers ──────────────────────────────────
  static double calculateBMI(double weightKg, double heightCm) {
    if (heightCm <= 0 || weightKg <= 0) return 0;
    final heightM = heightCm / 100.0;
    return weightKg / (heightM * heightM);
  }

  static String getBMILabel(double bmi) {
    if (bmi < 18.5) return 'Underweight';
    if (bmi < 25.0) return 'Normal';
    if (bmi < 30.0) return 'Overweight';
    return 'Obese';
  }

  static int strictnessFromLabel(String label) {
    switch (label.trim().toLowerCase()) {
      case 'flexible':
        return 25;
      case 'strict':
        return 85;
      case 'balanced':
      default:
        return 50;
    }
  }

  static String strictnessLabelFromInt(int value) {
    if (value >= 75) return 'Strict';
    if (value <= 35) return 'Flexible';
    return 'Balanced';
  }

  String get effectiveGoal =>
      (goalType != null && goalType!.trim().isNotEmpty) ? goalType! : goal;

  bool get effectiveOnboardingCompleted => onboardingCompleted || hasHealthData;

  double? get computedBmi {
    if (weightKg != null && heightCm != null && weightKg! > 0 && heightCm! > 0) {
      return double.parse(calculateBMI(weightKg!, heightCm!).toStringAsFixed(1));
    }
    return bmi;
  }

  // ── copyWith ───────────────────────────────────────────────────
  UserProfileModel copyWith({
    String? id,
    String? name,
    String? email,
    String? avatarUrl,
    String? dietType,
    List<String>? healthConditions,
    List<String>? allergies,
    String? goal,
    int? strictness,
    int? age,
    String? gender,
    double? weightKg,
    double? heightCm,
    double? bmi,
    double? targetWeightKg,
    bool clearTargetWeight = false,
    List<String>? preferredCuisines,
    List<String>? foodIntolerances,
    List<String>? foodsToAvoid,
    int? mealsPerDay,
    bool clearMealsPerDay = false,
    List<String>? dietaryRestrictions,
    String? additionalFoodPreferences,
    String? activityLevel,
    String? dailySteps,
    int? exerciseFrequency,
    bool clearExerciseFrequency = false,
    List<String>? exerciseTypes,
    int? workoutDurationMin,
    bool clearWorkoutDuration = false,
    String? occupationActivity,
    bool clearOccupationActivity = false,
    double? sleepDurationHrs,
    bool clearSleepDuration = false,
    String? goalType,
    String? goalPace,
    bool clearGoalPace = false,
    String? goalContext,
    String? strictnessLabel,
    bool? onboardingCompleted,
    DateTime? updatedAt,
  }) {
    return UserProfileModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      dietType: dietType ?? this.dietType,
      healthConditions: healthConditions ?? this.healthConditions,
      allergies: allergies ?? this.allergies,
      goal: goal ?? this.goal,
      strictness: strictness ?? this.strictness,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      weightKg: weightKg ?? this.weightKg,
      heightCm: heightCm ?? this.heightCm,
      bmi: bmi ?? this.bmi,
      targetWeightKg:
          clearTargetWeight ? null : (targetWeightKg ?? this.targetWeightKg),
      preferredCuisines: preferredCuisines ?? this.preferredCuisines,
      foodIntolerances: foodIntolerances ?? this.foodIntolerances,
      foodsToAvoid: foodsToAvoid ?? this.foodsToAvoid,
      mealsPerDay: clearMealsPerDay ? null : (mealsPerDay ?? this.mealsPerDay),
      dietaryRestrictions: dietaryRestrictions ?? this.dietaryRestrictions,
      additionalFoodPreferences:
          additionalFoodPreferences ?? this.additionalFoodPreferences,
      activityLevel: activityLevel ?? this.activityLevel,
      dailySteps: dailySteps ?? this.dailySteps,
      exerciseFrequency: clearExerciseFrequency
          ? null
          : (exerciseFrequency ?? this.exerciseFrequency),
      exerciseTypes: exerciseTypes ?? this.exerciseTypes,
      workoutDurationMin: clearWorkoutDuration
          ? null
          : (workoutDurationMin ?? this.workoutDurationMin),
      occupationActivity: clearOccupationActivity
          ? null
          : (occupationActivity ?? this.occupationActivity),
      sleepDurationHrs: clearSleepDuration
          ? null
          : (sleepDurationHrs ?? this.sleepDurationHrs),
      goalType: goalType ?? this.goalType,
      goalPace: clearGoalPace ? null : (goalPace ?? this.goalPace),
      goalContext: goalContext ?? this.goalContext,
      strictnessLabel: strictnessLabel ?? this.strictnessLabel,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // ── Supabase serialisation (snake_case column names) ───────────
  Map<String, dynamic> toSupabaseJson() => {
        'id': id,
        'name': name,
        'age': age,
        'gender': gender,
        'weight_kg': weightKg,
        'height_cm': heightCm,
        'bmi': computedBmi,
        'target_weight_kg': targetWeightKg,
        'diet_type': dietType,
        'cuisine_preferences': preferredCuisines,
        'health_conditions': healthConditions,
        'allergies': allergies,
        'food_intolerances': foodIntolerances,
        'foods_to_avoid': foodsToAvoid,
        'meals_per_day': mealsPerDay,
        'dietary_restrictions': dietaryRestrictions,
        'additional_food_preferences': additionalFoodPreferences,
        'activity_level': activityLevel,
        'daily_steps_range': dailySteps,
        'exercise_frequency': exerciseFrequency,
        'exercise_types': exerciseTypes,
        'workout_duration': workoutDurationMin,
        'occupation_activity': occupationActivity,
        'sleep_duration': sleepDurationHrs,
        'goal': effectiveGoal,
        'goal_type': effectiveGoal,
        'goal_pace': goalPace,
        'goal_context': goalContext,
        'strictness': strictness,
        'strictness_label': strictnessLabel,
        'onboarding_completed': onboardingCompleted,
        'profile_updated_at':
            (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
      };

  /// Computes a minimal map of ONLY the columns that changed compared to [previous],
  /// always preserving unrelated columns on Supabase partial updates.
  Map<String, dynamic> diffSupabaseFields(UserProfileModel previous) {
    final nextMap = toSupabaseJson();
    final prevMap = previous.toSupabaseJson();
    final patch = <String, dynamic>{};
    for (final entry in nextMap.entries) {
      if (entry.key == 'id' || entry.key == 'profile_updated_at') continue;
      final a = entry.value;
      final b = prevMap[entry.key];
      if (!_jsonEqual(a, b)) {
        patch[entry.key] = a;
      }
    }
    patch['profile_updated_at'] = DateTime.now().toUtc().toIso8601String();
    return patch;
  }

  static bool _jsonEqual(dynamic a, dynamic b) {
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (int i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return false;
      }
      return true;
    }
    return a == b;
  }

  factory UserProfileModel.fromSupabaseJson(Map<String, dynamic> json) {
    final rawStrictness = json['strictness'] as int? ?? 50;
    final rawStrictnessLabel = json['strictness_label'] as String?;
    final rawGoalType = json['goal_type'] as String?;
    final rawGoal = json['goal'] as String? ?? 'Maintain health';
    final w = (json['weight_kg'] as num?)?.toDouble();
    final h = (json['height_cm'] as num?)?.toDouble();
    final b = (json['bmi'] as num?)?.toDouble() ??
        ((w != null && h != null && h > 0)
            ? double.parse(calculateBMI(w, h).toStringAsFixed(1))
            : null);

    return UserProfileModel(
      id: json['id'] ?? '',
      name: json['name'] ?? 'User',
      email: '', // email lives in auth.users, not profiles table
      avatarUrl: json['avatar_url'] ?? '',
      dietType: json['diet_type'] ?? 'Standard',
      healthConditions: List<String>.from(json['health_conditions'] ?? []),
      allergies: List<String>.from(json['allergies'] ?? []),
      goal: rawGoal,
      strictness: rawStrictness,
      age: json['age'] as int?,
      gender: json['gender'] as String?,
      weightKg: w,
      heightCm: h,
      bmi: b,
      targetWeightKg: (json['target_weight_kg'] as num?)?.toDouble(),
      preferredCuisines: List<String>.from(
          json['cuisine_preferences'] ?? json['preferred_cuisines'] ?? []),
      foodIntolerances: List<String>.from(json['food_intolerances'] ?? []),
      foodsToAvoid: List<String>.from(json['foods_to_avoid'] ?? []),
      mealsPerDay: json['meals_per_day'] as int?,
      dietaryRestrictions:
          List<String>.from(json['dietary_restrictions'] ?? []),
      additionalFoodPreferences:
          json['additional_food_preferences'] as String? ?? '',
      activityLevel: json['activity_level'] as String?,
      dailySteps: (json['daily_steps_range'] ?? json['daily_steps']) as String?,
      exerciseFrequency: json['exercise_frequency'] as int?,
      exerciseTypes: List<String>.from(json['exercise_types'] ?? []),
      workoutDurationMin:
          (json['workout_duration'] ?? json['workout_duration_min']) as int?,
      occupationActivity: json['occupation_activity'] as String?,
      sleepDurationHrs:
          ((json['sleep_duration'] ?? json['sleep_duration_hrs']) as num?)
              ?.toDouble(),
      goalType: rawGoalType ?? rawGoal,
      goalPace: json['goal_pace'] as String?,
      goalContext: json['goal_context'] as String? ?? '',
      strictnessLabel:
          rawStrictnessLabel ?? strictnessLabelFromInt(rawStrictness),
      onboardingCompleted: json['onboarding_completed'] as bool? ??
          (w != null && h != null && (json['name'] as String?)?.isNotEmpty == true),
      updatedAt: (json['profile_updated_at'] ?? json['updated_at']) != null
          ? DateTime.tryParse(
              (json['profile_updated_at'] ?? json['updated_at']).toString())
          : null,
    );
  }

  // Local JSON (SharedPreferences mirror)
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'avatarUrl': avatarUrl,
        'dietType': dietType,
        'healthConditions': healthConditions,
        'allergies': allergies,
        'goal': effectiveGoal,
        'strictness': strictness,
        'age': age,
        'gender': gender,
        'weightKg': weightKg,
        'heightCm': heightCm,
        'bmi': computedBmi,
        'targetWeightKg': targetWeightKg,
        'preferredCuisines': preferredCuisines,
        'foodIntolerances': foodIntolerances,
        'foodsToAvoid': foodsToAvoid,
        'mealsPerDay': mealsPerDay,
        'dietaryRestrictions': dietaryRestrictions,
        'additionalFoodPreferences': additionalFoodPreferences,
        'activityLevel': activityLevel,
        'dailySteps': dailySteps,
        'exerciseFrequency': exerciseFrequency,
        'exerciseTypes': exerciseTypes,
        'workoutDurationMin': workoutDurationMin,
        'occupationActivity': occupationActivity,
        'sleepDurationHrs': sleepDurationHrs,
        'goalType': effectiveGoal,
        'goalPace': goalPace,
        'goalContext': goalContext,
        'strictnessLabel': strictnessLabel,
        'onboardingCompleted': onboardingCompleted,
        'updatedAt': updatedAt?.toIso8601String(),
      };

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    final rawStrictness = json['strictness'] as int? ?? 50;
    final rawGoalType = json['goalType'] as String?;
    final rawGoal = json['goal'] as String? ?? 'Maintain health';
    final w = (json['weightKg'] as num?)?.toDouble();
    final h = (json['heightCm'] as num?)?.toDouble();

    return UserProfileModel(
      id: json['id'] ?? '',
      name: json['name'] ?? 'User',
      email: json['email'] ?? '',
      avatarUrl: json['avatarUrl'] ?? '',
      dietType: json['dietType'] ?? 'Standard',
      healthConditions: List<String>.from(json['healthConditions'] ?? []),
      allergies: List<String>.from(json['allergies'] ?? []),
      goal: rawGoal,
      strictness: rawStrictness,
      age: json['age'] as int?,
      gender: json['gender'] as String?,
      weightKg: w,
      heightCm: h,
      bmi: (json['bmi'] as num?)?.toDouble(),
      targetWeightKg: (json['targetWeightKg'] as num?)?.toDouble(),
      preferredCuisines: List<String>.from(json['preferredCuisines'] ?? []),
      foodIntolerances: List<String>.from(json['foodIntolerances'] ?? []),
      foodsToAvoid: List<String>.from(json['foodsToAvoid'] ?? []),
      mealsPerDay: json['mealsPerDay'] as int?,
      dietaryRestrictions: List<String>.from(json['dietaryRestrictions'] ?? []),
      additionalFoodPreferences:
          json['additionalFoodPreferences'] as String? ?? '',
      activityLevel: json['activityLevel'] as String?,
      dailySteps: json['dailySteps'] as String?,
      exerciseFrequency: json['exerciseFrequency'] as int?,
      exerciseTypes: List<String>.from(json['exerciseTypes'] ?? []),
      workoutDurationMin: json['workoutDurationMin'] as int?,
      occupationActivity: json['occupationActivity'] as String?,
      sleepDurationHrs: (json['sleepDurationHrs'] as num?)?.toDouble(),
      goalType: rawGoalType ?? rawGoal,
      goalPace: json['goalPace'] as String?,
      goalContext: json['goalContext'] as String? ?? '',
      strictnessLabel: json['strictnessLabel'] as String? ??
          strictnessLabelFromInt(rawStrictness),
      onboardingCompleted: json['onboardingCompleted'] as bool? ?? false,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }

  bool get hasHealthData =>
      weightKg != null && heightCm != null && (bmi != null || heightCm! > 0);

  bool get hasPersonalData =>
      healthConditions.any((c) => c.trim().isNotEmpty) ||
      allergies.any((a) => a.trim().isNotEmpty) ||
      foodIntolerances.any((i) => i.trim().isNotEmpty) ||
      foodsToAvoid.any((f) => f.trim().isNotEmpty) ||
      dietaryRestrictions.any((r) => r.trim().isNotEmpty) ||
      (dietType.trim().isNotEmpty &&
          dietType.trim().toLowerCase() != 'standard');
}

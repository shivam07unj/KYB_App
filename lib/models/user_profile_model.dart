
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

  // Health data
  final int? age;
  final String? gender; // 'Male' | 'Female' | 'Other'
  final double? weightKg;
  final double? heightCm;
  final double? bmi;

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
  });

  // ── BMI Helpers ────────────────────────────────────────────────
  static double calculateBMI(double weightKg, double heightCm) {
    if (heightCm <= 0) return 0;
    final heightM = heightCm / 100.0;
    return weightKg / (heightM * heightM);
  }

  static String getBMILabel(double bmi) {
    if (bmi < 18.5) return 'Underweight';
    if (bmi < 25.0) return 'Normal';
    if (bmi < 30.0) return 'Overweight';
    return 'Obese';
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
        'bmi': bmi,
        'diet_type': dietType,
        'health_conditions': healthConditions,
        'allergies': allergies,
        'goal': goal,
        'strictness': strictness,
      };

  factory UserProfileModel.fromSupabaseJson(Map<String, dynamic> json) {
    return UserProfileModel(
      id: json['id'] ?? '',
      name: json['name'] ?? 'User',
      email: '', // email lives in auth.users, not profiles table
      avatarUrl: json['avatar_url'] ?? '',
      dietType: json['diet_type'] ?? 'Standard',
      healthConditions:
          List<String>.from(json['health_conditions'] ?? []),
      allergies: List<String>.from(json['allergies'] ?? []),
      goal: json['goal'] ?? 'Maintain health',
      strictness: json['strictness'] ?? 50,
      age: json['age'] as int?,
      gender: json['gender'] as String?,
      weightKg: (json['weight_kg'] as num?)?.toDouble(),
      heightCm: (json['height_cm'] as num?)?.toDouble(),
      bmi: (json['bmi'] as num?)?.toDouble(),
    );
  }

  // Legacy JSON (kept for backward-compat with any local use)
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'avatarUrl': avatarUrl,
        'dietType': dietType,
        'healthConditions': healthConditions,
        'allergies': allergies,
        'goal': goal,
        'strictness': strictness,
        'age': age,
        'gender': gender,
        'weightKg': weightKg,
        'heightCm': heightCm,
        'bmi': bmi,
      };

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    return UserProfileModel(
      id: json['id'] ?? '',
      name: json['name'] ?? 'User',
      email: json['email'] ?? '',
      avatarUrl: json['avatarUrl'] ?? '',
      dietType: json['dietType'] ?? 'Standard',
      healthConditions:
          List<String>.from(json['healthConditions'] ?? []),
      allergies: List<String>.from(json['allergies'] ?? []),
      goal: json['goal'] ?? 'Maintain health',
      strictness: json['strictness'] ?? 50,
      age: json['age'] as int?,
      gender: json['gender'] as String?,
      weightKg: (json['weightKg'] as num?)?.toDouble(),
      heightCm: (json['heightCm'] as num?)?.toDouble(),
      bmi: (json['bmi'] as num?)?.toDouble(),
    );
  }

  bool get hasHealthData =>
      weightKg != null && heightCm != null && bmi != null;

  bool get hasPersonalData =>
      healthConditions.any((c) => c.trim().isNotEmpty) ||
      allergies.any((a) => a.trim().isNotEmpty);
}

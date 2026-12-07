enum PersonalWarningType { allergen, condition }

enum WarningSeverity { avoid, caution }

class PersonalWarning {
  final PersonalWarningType type;
  final WarningSeverity severity;
  final String target;
  final String reason;
  final bool estimatedFromIngredients;
  final bool measured;
  final List<String> conditions;

  const PersonalWarning({
    required this.type,
    required this.severity,
    required this.target,
    required this.reason,
    this.estimatedFromIngredients = false,
    this.measured = true,
    this.conditions = const [],
  });

  String get formatted {
    final prefix = severity == WarningSeverity.avoid ? 'Avoid' : 'Caution';
    return '$prefix ($target): $reason';
  }

  String get displayReason => conditions.isEmpty || conditions.contains('general')
      ? reason
      : '$reason (${conditions.join(', ')})';

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'severity': severity.name,
        'target': target,
        'reason': reason,
        'estimatedFromIngredients': estimatedFromIngredients,
        'measured': measured,
        'conditions': conditions,
      };

  factory PersonalWarning.fromJson(Map<String, dynamic> json) {
    final typeStr = (json['type'] as String? ?? 'condition').toLowerCase();
    final sevStr = (json['severity'] as String? ?? 'caution').toLowerCase();
    return PersonalWarning(
      type: typeStr == 'allergen'
          ? PersonalWarningType.allergen
          : PersonalWarningType.condition,
      severity: sevStr == 'avoid'
          ? WarningSeverity.avoid
          : WarningSeverity.caution,
      target: json['target'] as String? ??
          json['ingredient_or_nutrient'] as String? ??
          '',
      reason: json['reason'] as String? ?? '',
      estimatedFromIngredients:
          json['estimatedFromIngredients'] as bool? ?? false,
      measured: json['measured'] as bool? ??
          !(json['estimatedFromIngredients'] as bool? ?? false),
      conditions: List<String>.from(json['conditions'] as List? ?? const []),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PersonalWarning &&
          runtimeType == other.runtimeType &&
          type == other.type &&
          severity == other.severity &&
          target == other.target &&
          reason == other.reason &&
          estimatedFromIngredients == other.estimatedFromIngredients &&
          measured == other.measured &&
          _sameStrings(conditions, other.conditions);

  @override
  int get hashCode =>
      Object.hash(type, severity, target, reason, estimatedFromIngredients,
          measured, Object.hashAll(conditions));

  static bool _sameStrings(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

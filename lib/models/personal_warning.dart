enum PersonalWarningType { allergen, condition }

enum WarningSeverity { avoid, caution }

class PersonalWarning {
  final PersonalWarningType type;
  final WarningSeverity severity;
  final String target;
  final String reason;
  final bool estimatedFromIngredients;

  const PersonalWarning({
    required this.type,
    required this.severity,
    required this.target,
    required this.reason,
    this.estimatedFromIngredients = false,
  });

  String get formatted {
    final prefix = severity == WarningSeverity.avoid ? 'Avoid' : 'Caution';
    return '$prefix ($target): $reason';
  }

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'severity': severity.name,
        'target': target,
        'reason': reason,
        'estimatedFromIngredients': estimatedFromIngredients,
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
          estimatedFromIngredients == other.estimatedFromIngredients;

  @override
  int get hashCode =>
      Object.hash(type, severity, target, reason, estimatedFromIngredients);
}

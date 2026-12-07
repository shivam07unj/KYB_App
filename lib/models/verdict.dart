/// Three-level product verdict replacing legacy EAT / MODERATE / AVOID labels
/// and four-band score text.
enum Verdict { safe, caution, avoid }

extension VerdictX on Verdict {
  String get label {
    switch (this) {
      case Verdict.safe:
        return 'Safe';
      case Verdict.caution:
        return 'Caution';
      case Verdict.avoid:
        return 'Avoid';
    }
  }

  String get upperLabel => label.toUpperCase();
}

/// Parses both new [Verdict] strings (`safe`, `caution`, `avoid`) and legacy
/// recommendation / band strings (`EAT`, `MODERATE`, `LIMIT`, `Great choice!`,
/// `Okay in moderation`, `Caution advised`, `Avoid if possible`).
Verdict verdictFromString(String? raw, {Verdict fallback = Verdict.caution}) {
  final norm = raw?.trim().toLowerCase() ?? '';
  if (norm.isEmpty) return fallback;

  if (norm == 'safe' || norm == 'eat' || norm.contains('great choice')) {
    return Verdict.safe;
  }
  if (norm == 'avoid' || norm.contains('avoid if possible')) {
    return Verdict.avoid;
  }
  if (norm == 'caution' ||
      norm == 'moderate' ||
      norm == 'limit' ||
      norm.contains('caution') ||
      norm.contains('moderation')) {
    return Verdict.caution;
  }
  return fallback;
}

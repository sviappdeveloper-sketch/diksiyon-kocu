/// Diksiyon Analizi report (ARCHITECTURE §5, §5b).
class Defect {
  const Defect({
    required this.category,
    required this.title,
    required this.severity,
    required this.examples,
    required this.explanation,
    required this.drill,
  });

  final String category;
  final String title;

  /// 'yuksek' | 'orta' | 'dusuk'
  final String severity;
  final List<String> examples;
  final String explanation;
  final String drill;

  int get severityRank => switch (severity) {
        'yuksek' => 0,
        'orta' => 1,
        _ => 2,
      };

  String get severityLabel => switch (severity) {
        'yuksek' => 'Yüksek',
        'orta' => 'Orta',
        _ => 'Düşük',
      };

  String get categoryLabel => categoryLabels[category] ?? category;

  static const Map<String, String> categoryLabels = {
    'telaffuz': 'Telaffuz',
    'vurgu': 'Vurgu',
    'tonlama': 'Tonlama',
    'durak': 'Durak',
    'hiz': 'Hız',
    'netlik': 'Netlik',
    'akicilik': 'Akıcılık',
    'ifade': 'İfade',
  };

  factory Defect.fromJson(Map<String, dynamic> json) {
    final severity = (json['severity'] as String? ?? 'orta').toLowerCase();
    return Defect(
      category: (json['category'] as String? ?? '').toLowerCase(),
      title: json['title'] as String? ?? '',
      severity: const {'yuksek', 'orta', 'dusuk'}.contains(severity)
          ? severity
          : 'orta',
      examples: _strings(json['examples']),
      explanation: json['explanation'] as String? ?? '',
      drill: json['drill'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'category': category,
        'title': title,
        'severity': severity,
        'examples': examples,
        'explanation': explanation,
        'drill': drill,
      };
}

class DiagnosisReport {
  const DiagnosisReport({
    required this.headline,
    required this.summary,
    required this.defects,
    required this.strengths,
    required this.gaps,
    required this.focusTags,
    required this.recommendedModuleIds,
  });

  final String headline;
  final String summary;
  final List<Defect> defects;
  final List<String> strengths;
  final List<String> gaps;
  final List<String> focusTags;
  final List<String> recommendedModuleIds;

  factory DiagnosisReport.fromJson(Map<String, dynamic> json) {
    final headline = json['headline'];
    final summary = json['summary'];
    if (headline is! String || summary is! String) {
      throw const FormatException('Report is missing headline or summary');
    }
    final rawDefects = json['defects'];
    final defects = rawDefects is List
        ? rawDefects
            .whereType<Map>()
            .map((d) => Defect.fromJson(Map<String, dynamic>.from(d)))
            .where((d) => d.title.isNotEmpty)
            .toList()
        : <Defect>[];
    defects.sort((a, b) => a.severityRank.compareTo(b.severityRank));
    return DiagnosisReport(
      headline: headline,
      summary: summary,
      defects: defects.take(8).toList(growable: false),
      strengths: _strings(json['strengths']),
      gaps: _strings(json['gaps']),
      focusTags: _strings(json['focusTags']),
      recommendedModuleIds: _strings(json['recommendedModuleIds']),
    );
  }

  /// Keeps only module ids that exist in the curriculum.
  DiagnosisReport withKnownModules(Set<String> knownModuleIds) {
    return DiagnosisReport(
      headline: headline,
      summary: summary,
      defects: defects,
      strengths: strengths,
      gaps: gaps,
      focusTags: focusTags,
      recommendedModuleIds: recommendedModuleIds
          .where(knownModuleIds.contains)
          .toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() => {
        'headline': headline,
        'summary': summary,
        'defects': defects.map((d) => d.toJson()).toList(),
        'strengths': strengths,
        'gaps': gaps,
        'focusTags': focusTags,
        'recommendedModuleIds': recommendedModuleIds,
      };
}

/// A saved analysis: report + numbers (Firestore `users/{uid}/reports/{id}`).
class SavedReport {
  const SavedReport({
    required this.id,
    required this.createdAt,
    required this.average,
    required this.level,
    required this.scoreAverages,
    this.report,
  });

  final String id;
  final DateTime? createdAt;
  final double average;
  final int level;
  final Map<String, double> scoreAverages;

  /// Null when the AI report could not be produced (scores still saved).
  final DiagnosisReport? report;

  factory SavedReport.fromJson(String id, Map<String, dynamic> json) {
    final rawCreated = json['createdAt'];
    DateTime? createdAt;
    if (rawCreated is DateTime) createdAt = rawCreated;
    if (rawCreated is String) createdAt = DateTime.tryParse(rawCreated);
    final rawScores = json['scoreAverages'];
    final scores = <String, double>{};
    if (rawScores is Map) {
      rawScores.forEach((k, v) {
        if (k is String && v is num) scores[k] = v.toDouble();
      });
    }
    DiagnosisReport? report;
    final rawReport = json['report'];
    if (rawReport is Map) {
      try {
        report = DiagnosisReport.fromJson(Map<String, dynamic>.from(rawReport));
      } on FormatException {
        report = null;
      }
    }
    return SavedReport(
      id: id,
      createdAt: createdAt,
      average: (json['average'] as num?)?.toDouble() ?? 0,
      level: (json['level'] as num?)?.toInt() ?? 1,
      scoreAverages: scores,
      report: report,
    );
  }
}

List<String> _strings(Object? raw) => raw is List
    ? raw.whereType<String>().where((s) => s.trim().isNotEmpty).toList(
          growable: false,
        )
    : const <String>[];

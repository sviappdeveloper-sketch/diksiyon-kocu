class EvaluationScores {
  const EvaluationScores({
    required this.telaffuz,
    required this.vurgu,
    required this.tonlama,
    required this.durak,
    required this.hiz,
    required this.netlik,
    required this.akicilik,
    this.unmeasured = const {},
  });

  /// Criteria the phone cannot judge on its own (telaffuz, vurgu need a
  /// listener). They are hidden and left out of averages.
  final Set<String> unmeasured;

  final int telaffuz;
  final int vurgu;
  final int tonlama;
  final int durak;
  final int hiz;
  final int netlik;
  final int akicilik;

  factory EvaluationScores.fromJson(Map<String, dynamic> json) {
    return EvaluationScores(
      telaffuz: _parseScore(json, 'telaffuz'),
      vurgu: _parseScore(json, 'vurgu'),
      tonlama: _parseScore(json, 'tonlama'),
      durak: _parseScore(json, 'durak'),
      hiz: _parseScore(json, 'hiz'),
      netlik: _parseScore(json, 'netlik'),
      akicilik: _parseScore(json, 'akicilik'),
    );
  }

  static int _parseScore(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! num) {
      throw FormatException('Missing or invalid score "$key"');
    }
    return value.round().clamp(0, 100);
  }

  Map<String, int> toJson() => {
        'telaffuz': telaffuz,
        'vurgu': vurgu,
        'tonlama': tonlama,
        'durak': durak,
        'hiz': hiz,
        'netlik': netlik,
        'akicilik': akicilik,
      }..removeWhere((key, _) => unmeasured.contains(key));

  List<({String key, String label, int value})> get labeledEntries => [
        for (final e in _allEntries)
          if (!unmeasured.contains(e.key)) e,
      ];

  List<({String key, String label, int value})> get _allEntries => [
        (key: 'telaffuz', label: 'Telaffuz', value: telaffuz),
        (key: 'vurgu', label: 'Vurgu', value: vurgu),
        (key: 'tonlama', label: 'Tonlama', value: tonlama),
        (key: 'durak', label: 'Durak', value: durak),
        (key: 'hiz', label: 'Hız', value: hiz),
        (key: 'netlik', label: 'Netlik', value: netlik),
        (key: 'akicilik', label: 'Akıcılık', value: akicilik),
      ];
}

class EvaluationIssue {
  const EvaluationIssue({
    required this.word,
    required this.said,
    required this.correct,
    required this.type,
    required this.tip,
  });

  final String word;
  final String said;
  final String correct;
  final String type;
  final String tip;

  /// Clean version of [correct] suitable for TTS playback (removes length `:` markers).
  String get speakableCorrect => correct.replaceAll(':', '').trim();

  factory EvaluationIssue.fromJson(Map<String, dynamic> json) {
    final word = json['word'];
    final said = json['said'];
    final correct = json['correct'];
    final type = json['type'];
    final tip = json['tip'];

    if (word is! String ||
        said is! String ||
        correct is! String ||
        type is! String ||
        tip is! String) {
      throw const FormatException('Invalid EvaluationIssue entry');
    }

    return EvaluationIssue(
      word: word,
      said: said,
      correct: correct,
      type: type,
      tip: tip,
    );
  }

  Map<String, dynamic> toJson() => {
        'word': word,
        'said': said,
        'correct': correct,
        'type': type,
        'tip': tip,
      };
}

class EvaluationResult {
  const EvaluationResult({
    required this.transcript,
    required this.overall,
    required this.scores,
    required this.wpm,
    required this.issues,
    required this.strengths,
    required this.nextSteps,
    required this.summary,
    this.onDevice = false,
  });

  /// Scored by the phone itself (no AI request).
  final bool onDevice;

  final String transcript;
  final int overall;
  final EvaluationScores scores;
  final int wpm;
  final List<EvaluationIssue> issues;
  final List<String> strengths;
  final List<String> nextSteps;
  final String summary;

  factory EvaluationResult.fromJson(Map<String, dynamic> json) {
    final transcript = json['transcript'];
    final overall = json['overall'];
    final rawScores = json['scores'];
    final wpm = json['wpm'];
    final rawIssues = json['issues'];
    final rawStrengths = json['strengths'];
    final rawNextSteps = json['nextSteps'];
    final summary = json['summary'];

    if (transcript is! String) {
      throw const FormatException('Missing or invalid "transcript"');
    }
    if (overall is! num) {
      throw const FormatException('Missing or invalid "overall"');
    }
    if (rawScores is! Map) {
      throw const FormatException('Missing or invalid "scores"');
    }
    if (wpm is! num) {
      throw const FormatException('Missing or invalid "wpm"');
    }
    if (rawIssues is! List) {
      throw const FormatException('Missing or invalid "issues"');
    }
    if (rawStrengths is! List) {
      throw const FormatException('Missing or invalid "strengths"');
    }
    if (rawNextSteps is! List) {
      throw const FormatException('Missing or invalid "nextSteps"');
    }
    if (summary is! String) {
      throw const FormatException('Missing or invalid "summary"');
    }

    final scores = EvaluationScores.fromJson(
      Map<String, dynamic>.from(rawScores),
    );
    final issues = rawIssues
        .map((item) {
          if (item is! Map) {
            throw const FormatException('Issue item is not an object');
          }
          return EvaluationIssue.fromJson(Map<String, dynamic>.from(item));
        })
        .toList(growable: false);

    final strengths = rawStrengths
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(3)
        .toList(growable: false);
    final nextSteps = rawNextSteps
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(3)
        .toList(growable: false);

    return EvaluationResult(
      transcript: transcript,
      overall: overall.round().clamp(0, 100),
      scores: scores,
      wpm: wpm.round().clamp(0, 1000),
      issues: issues,
      strengths: strengths,
      nextSteps: nextSteps,
      summary: summary,
    );
  }

  EvaluationResult copyWith({int? wpm}) => EvaluationResult(
        onDevice: onDevice,
        transcript: transcript,
        overall: overall,
        scores: scores,
        wpm: wpm ?? this.wpm,
        issues: issues,
        strengths: strengths,
        nextSteps: nextSteps,
        summary: summary,
      );

  Map<String, dynamic> toJson() => {
        'transcript': transcript,
        'overall': overall,
        'scores': scores.toJson(),
        'wpm': wpm,
        'issues': issues.map((i) => i.toJson()).toList(growable: false),
        'strengths': strengths,
        'nextSteps': nextSteps,
        'summary': summary,
        if (onDevice) 'onDevice': true,
      };
}

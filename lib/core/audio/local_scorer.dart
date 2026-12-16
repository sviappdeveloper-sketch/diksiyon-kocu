import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;

import '../data/models/curriculum.dart';
import '../data/models/diagnosis_report.dart';
import '../data/models/evaluation_result.dart';
import 'speech_metrics.dart';

/// The app's own diction scoring: runs on the phone in about a second, with
/// no AI request and no quota.
///
/// It measures what can be heard from the sound itself: speed, pauses,
/// pitch movement (tonlama), loudness and phrase endings (netlik) and
/// hesitations (akıcılık). Telaffuz and vurgu need someone who understands
/// the words, so they are left to the optional AI coach.
abstract final class LocalScorer {
  static const Set<String> unmeasured = {'telaffuz', 'vurgu'};

  /// Scores [wav] in a background isolate. Returns null when the bytes are
  /// not a WAV file the analyzer understands.
  static Future<EvaluationResult?> scoreWav(
    Uint8List wav,
    Exercise exercise,
  ) async {
    final isWav =
        wav.length > 44 &&
        String.fromCharCodes(wav.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(wav.sublist(8, 12)) == 'WAVE';
    if (!isWav) return null;
    return compute(_scoreInIsolate, (wav: wav, exercise: _ExerciseLite.of(exercise)));
  }

  static EvaluationResult? _scoreInIsolate(
    ({Uint8List wav, _ExerciseLite exercise}) input,
  ) {
    final e = input.exercise;
    final prepared = SpeechAnalyzer.prepare(
      input.wav,
      referenceText: e.isFree ? null : e.text,
    );
    if (prepared == null) return null;
    return score(
      prepared,
      text: e.text,
      isFree: e.isFree,
      targetWpm: e.targetWpm,
      defaultWpm: e.defaultWpm,
      focus: e.focus,
    );
  }

  static EvaluationResult score(
    PreparedSpeech speech, {
    String? text,
    bool isFree = false,
    int? targetWpm,
    int defaultWpm = 140,
    List<String> focus = const [],
  }) {
    final m = speech.metrics;
    final p = speech.prosody;
    if (m.isSilent || p == null) {
      return EvaluationResult(
        transcript: '',
        overall: 0,
        scores: const EvaluationScores(
          telaffuz: 0,
          vurgu: 0,
          tonlama: 0,
          durak: 0,
          hiz: 0,
          netlik: 0,
          akicilik: 0,
          unmeasured: unmeasured,
        ),
        wpm: 0,
        issues: const [],
        strengths: const [],
        nextSteps: const ['Mikrofona 20–30 cm uzaktan, sesli ve net oku.'],
        summary: 'Kayıtta konuşma duyulmadı. Lütfen tekrar kaydet.',
        onDevice: true,
      );
    }

    // Speed: known text → exact words per minute; free talk → estimated
    // from syllables (calibrated on news-reader recordings: ~2.1 detected peaks a word).
    final wpm =
        m.wpm ??
        (m.speakingSeconds >= 1
            ? (p.syllableCount / 2.1 / m.speakingSeconds * 60).round()
            : 0);
    final target = targetWpm ?? defaultWpm;
    final speedOff = target == 0 ? 0.0 : (wpm - target) / target;
    final hiz = _clamp(100 - math.max(0, speedOff.abs() - 0.08) * 200, 20);

    // Pauses: a sentence end inside the text needs a pause; a comma may
    // or may not get one. Too few breaks or pauses beyond the punctuation
    // both cost points. Free talk: 1–5 pauses per 10 seconds is natural.
    final t = (text ?? '').trimRight();
    final int minPauses;
    final int maxPauses;
    final int sentenceEnds;
    if (isFree) {
      minPauses = (m.speakingSeconds / 10).floor();
      maxPauses = (m.speakingSeconds / 2).ceil();
      sentenceEnds = (m.speakingSeconds / 6).round();
    } else {
      final ends = RegExp(r'[.!?]').allMatches(t).length;
      final innerEnds = ends - (RegExp(r'[.!?]$').hasMatch(t) ? 1 : 0);
      final commas = RegExp(r'[,;:–—]').allMatches(t).length;
      minPauses = innerEnds;
      maxPauses = innerEnds + commas + 1;
      sentenceEnds = ends;
    }
    final missing = math.max(0, minPauses - m.pauseCount);
    final excess = math.max(0, m.pauseCount - maxPauses);
    // Long pauses are fine only between sentences, and never over 1.8 s.
    final veryLong = p.pauseSeconds.where((x) => x >= 1.8).length;
    final int extraLong = math.max(
      veryLong,
      m.longPauseCount - math.max(0, sentenceEnds - 1).toInt(),
    );
    final durak = _clamp(100 - missing * 15 - excess * 10 - extraLong * 10, 20);

    // Tonlama: spread of the pitch in semitones; 2.5–6 sounds lively,
    // under 1.5 is monotone, over 8 sounds exaggerated.
    final st = p.pitchStdSemitones;
    final double tonlama;
    if (p.pitchFrames < 10) {
      tonlama = 60;
    } else if (st < 1.5) {
      tonlama = 40 + st / 1.5 * 15;
    } else if (st < 2.5) {
      tonlama = 55 + (st - 1.5) * 35;
    } else if (st <= 6) {
      tonlama = 90 + math.min(10, (st - 2.5) * 4);
    } else {
      tonlama = math.max(65, 100 - (st - 6) * 8);
    }

    // Netlik: enough voice over the room noise, and phrase endings that do
    // not fade away.
    final loud = p.meanVoicedDb;
    final base = loud < -40
        ? 50.0
        : loud < -28
        ? 50 + (loud + 40) / 12 * 45
        : 95.0;
    final snr = loud - p.noiseFloorDb;
    final netlik = _clamp(
      base -
          math.max(0, p.phraseEndDropDb - 5) * 4 -
          (snr < 15 ? (15 - snr) * 2 : 0),
      20,
    );

    // Akıcılık: pauses beyond the expected ones and tiny sound bursts
    // ("ee", false starts), per minute.
    final minutes = math.max(m.speakingSeconds / 60, 0.25);
    final hesitations = excess + p.shortBursts + extraLong;
    final akicilik = _clamp(100 - hesitations / minutes * 5, 25);

    final scores = EvaluationScores(
      telaffuz: 0,
      vurgu: 0,
      tonlama: tonlama.round(),
      durak: durak.round(),
      hiz: hiz.round(),
      netlik: netlik.round(),
      akicilik: akicilik.round(),
      unmeasured: unmeasured,
    );

    var weightSum = 0.0;
    var total = 0.0;
    for (final entry in scores.labeledEntries) {
      final w = focus.contains(entry.key) ? 2.0 : 1.0;
      weightSum += w;
      total += entry.value * w;
    }
    final overall = (total / weightSum).round();

    final notes = _notes(
      wpm: wpm,
      target: target,
      speedOff: speedOff,
      missing: missing,
      excess: excess,
      extraLong: extraLong,
      st: st,
      hasPitch: p.pitchFrames >= 10,
      drop: p.phraseEndDropDb,
      quiet: loud < -34,
      hesitations: hesitations,
      scores: scores,
    );

    return EvaluationResult(
      transcript: '',
      overall: overall,
      scores: scores,
      wpm: wpm,
      issues: const [],
      strengths: notes.strengths,
      nextSteps: notes.nextSteps,
      summary: notes.summary,
      onDevice: true,
    );
  }

  static double _clamp(num v, num min) => v.clamp(min, 100).toDouble();

  static ({List<String> strengths, List<String> nextSteps, String summary})
  _notes({
    required int wpm,
    required int target,
    required double speedOff,
    required int missing,
    required int excess,
    required int extraLong,
    required double st,
    required bool hasPitch,
    required double drop,
    required bool quiet,
    required int hesitations,
    required EvaluationScores scores,
  }) {
    final strengths = <String>[];
    final steps = <String>[];

    if (speedOff.abs() <= 0.1) {
      strengths.add('Hızın hedefe çok yakın ($wpm kelime/dk).');
    } else if (speedOff > 0) {
      steps.add(
        'Biraz yavaşla: $wpm kelime/dk okudun, hedef $target civarı.',
      );
    } else {
      steps.add('Biraz hızlan: $wpm kelime/dk okudun, hedef $target civarı.');
    }

    if (missing > 0) {
      steps.add('Cümle aralarında kısa duraklar ver, nefesini oraya planla.');
    } else if (excess > 0) {
      steps.add('Cümle ortasında durma; durakları noktalama yerlerine sakla.');
    } else {
      strengths.add('Durakların noktalama yerleriyle uyumlu.');
    }
    if (extraLong > 0) {
      steps.add('Uzun sessizliklerden kaçın; nefesi kısa ve sessiz al.');
    }

    if (hasPitch) {
      if (st < 2) {
        steps.add('Sesin tekdüze kaldı; önemli kelimelerde sesini yükselt.');
      } else if (st > 7) {
        steps.add('Ses inip çıkışların abartılı; daha doğal bir tonla oku.');
      } else {
        strengths.add('Tonlaman canlı, tekdüze değil.');
      }
    }

    if (drop > 7) {
      steps.add('Cümle sonlarında sesin düşüyor; son heceyi de duyur.');
    } else {
      strengths.add('Cümle sonlarında sesini koruyorsun.');
    }
    if (quiet) {
      steps.add('Biraz daha yüksek sesle ve mikrofona yakın konuş.');
    }
    if (hesitations == 0) strengths.add('Takılmadan, akıcı okudun.');

    final entries = scores.labeledEntries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final weakest = entries.first;
    final best = entries.last;
    final summary =
        'En iyi yönün ${best.label.toLowerCase()} (${best.value}); '
        'en çok ${weakest.label.toLowerCase()} üzerinde çalışmalısın '
        '(${weakest.value}).';

    return (
      strengths: strengths.take(3).toList(growable: false),
      nextSteps: steps.take(3).toList(growable: false),
      summary: summary,
    );
  }

  /// A report built from on-device scores, so the Diksiyon Analizi finishes
  /// without an AI request.
  static DiagnosisReport report(
    Map<String, EvaluationResult> results, {
    required Set<String> knownModules,
  }) {
    const labels = {
      'tonlama': 'Tonlama',
      'durak': 'Durak',
      'hiz': 'Hız',
      'netlik': 'Netlik',
      'akicilik': 'Akıcılık',
    };
    const modulesFor = {
      'tonlama': ['tonlama', 'haber'],
      'durak': ['durak', 'nefes'],
      'hiz': ['durak', 'haber'],
      'netlik': ['isinma', 'unluler', 'nefes'],
      'akicilik': ['akicilik', 'isinma'],
    };
    const titles = {
      'tonlama': 'Tekdüze ya da abartılı tonlama',
      'durak': 'Durakların yeri ve sayısı',
      'hiz': 'Okuma hızı hedefin dışında',
      'netlik': 'Ses gücü ve cümle sonları',
      'akicilik': 'Takılma ve duraksamalar',
    };
    const drills = {
      'tonlama': 'Bir haber cümlesini önce düz, sonra en önemli kelimeyi '
          'vurgulayarak oku; farkı dinle.',
      'durak': 'Metni okumadan önce virgül ve noktalara kurşun kalemle '
          'nefes işareti koy.',
      'hiz': 'Bir dakikalık metni kronometreyle oku ve hedef hıza göre '
          'ayarla.',
      'netlik': 'Kalem dişte 5 cümle oku, sonra kalemsiz tekrar et; son '
          'heceleri duyur.',
      'akicilik': 'Günde 3 tekerlemeyi önce yavaş, sonra hızlanarak hatasız '
          'söyle.',
    };

    final averages = <String, double>{};
    for (final key in labels.keys) {
      final values = [
        for (final r in results.values)
          if (r.scores.toJson()[key] != null) r.scores.toJson()[key]!,
      ];
      if (values.isNotEmpty) {
        averages[key] = values.reduce((a, b) => a + b) / values.length;
      }
    }
    final sorted = averages.keys.toList()
      ..sort((a, b) => averages[a]!.compareTo(averages[b]!));
    final weak = sorted.where((k) => averages[k]! < 80).toList();

    final defects = [
      for (final k in weak.take(4))
        Defect(
          category: k,
          title: titles[k]!,
          severity: averages[k]! < 55
              ? 'yuksek'
              : averages[k]! < 70
              ? 'orta'
              : 'dusuk',
          examples: [
            for (final r in results.values)
              ...r.nextSteps.where((s) => _belongs(k, s)).take(1),
          ].take(3).toList(),
          explanation:
              '${labels[k]} ortalaman ${averages[k]!.round()}/100; haber '
              'sunumunda bu, dinleyicinin dikkatini doğrudan etkiler.',
          drill: drills[k]!,
        ),
    ];
    final strengths = [
      for (final k in sorted.reversed.where((k) => averages[k]! >= 80).take(3))
        '${labels[k]} güçlü (${averages[k]!.round()}/100).',
    ];
    final modules = <String>[
      for (final k in (weak.isEmpty ? sorted.take(2) : weak))
        ...modulesFor[k]!.where(knownModules.contains),
    ];
    final recommended = <String>[];
    for (final id in [...modules, 'unluler', 'unsuzler', 'vurgu']) {
      if (knownModules.contains(id) && !recommended.contains(id)) {
        recommended.add(id);
      }
      if (recommended.length == 5) break;
    }

    final headline = weak.isEmpty
        ? 'Sesin, hızın ve durakların dengeli'
        : '${labels[weak.first]} en çok çalışman gereken alan';
    return DiagnosisReport(
      headline: headline,
      summary:
          'Bu rapor kayıtlarının telefonda ölçülen hız, durak, tonlama, '
          'netlik ve akıcılık değerlerinden hazırlandı. Telaffuz ve vurgu '
          'için kayıtlarını koça dinletebilirsin.',
      defects: defects,
      strengths: strengths,
      gaps: const [
        'Telaffuz ve vurgu henüz ölçülmedi (koç değerlendirmesi gerekir).',
      ],
      focusTags: sorted.take(3).toList(),
      recommendedModuleIds: recommended,
    );
  }

  static bool _belongs(String key, String note) {
    final n = note.toLowerCase();
    return switch (key) {
      'hiz' => n.contains('kelime/dk'),
      'durak' => n.contains('durak') || n.contains('sessizlik'),
      'tonlama' => n.contains('ton') || n.contains('inip'),
      'netlik' => n.contains('cümle sonlarında') || n.contains('yüksek sesle'),
      _ => false,
    };
  }
}

/// The parts of an [Exercise] the isolate needs (sendable, no callbacks).
class _ExerciseLite {
  const _ExerciseLite({
    required this.text,
    required this.isFree,
    required this.targetWpm,
    required this.defaultWpm,
    required this.focus,
  });

  factory _ExerciseLite.of(Exercise e) => _ExerciseLite(
    text: e.text,
    isFree: e.type == ExerciseType.free,
    targetWpm: e.targetWpm,
    defaultWpm: switch (e.type) {
      ExerciseType.news => 150,
      ExerciseType.warmup => 160,
      _ => e.format == 'tekerleme' ? 160 : 140,
    },
    focus: e.focus,
  );

  final String? text;
  final bool isFree;
  final int? targetWpm;
  final int defaultWpm;
  final List<String> focus;
}

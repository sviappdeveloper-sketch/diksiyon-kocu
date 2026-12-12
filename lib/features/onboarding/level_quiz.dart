import '../../core/data/level_calculator.dart';

/// What a question measures.
enum QuizKind {
  /// Profile question (goal, weakness, strength): no right answer.
  profile,

  /// Knowledge question with one correct option.
  knowledge,

  /// Listening question: a professional recording is played only once,
  /// then the user answers.
  listening,
}

class QuizOption {
  const QuizOption(this.text, {this.correct = false, this.tag, this.points});

  final String text;

  /// True for the right answer of knowledge/listening questions.
  final bool correct;

  /// Profile tag (goal id, score key of a weakness/strength).
  final String? tag;

  /// Self-assessment points (0..3) for profile questions that count
  /// towards the level.
  final int? points;
}

class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.kind,
    required this.prompt,
    required this.options,
    this.hint,
    this.audioAsset,
    this.audioText,
    this.multi = false,
  });

  final String id;
  final QuizKind kind;
  final String prompt;
  final String? hint;
  final List<QuizOption> options;

  /// Studio recording bundled with the app (preferred).
  final String? audioAsset;

  /// Text read by the AI voice when [audioAsset] is not bundled yet.
  final String? audioText;

  /// More than one option may be chosen.
  final bool multi;
}

/// Result of the Seviye Belirleme test.
class LevelQuizResult {
  const LevelQuizResult({
    required this.score,
    required this.level,
    required this.goal,
    required this.weaknesses,
    required this.strengths,
    required this.knowledgeCorrect,
    required this.listeningCorrect,
    required this.answers,
  });

  /// 0..100.
  final double score;
  final int level;
  final String? goal;
  final List<String> weaknesses;
  final List<String> strengths;
  final int knowledgeCorrect;
  final int listeningCorrect;

  /// question id → chosen option index.
  final Map<String, List<int>> answers;

  Map<String, dynamic> toJson() => {
    'score': score,
    'level': level,
    if (goal != null) 'goal': goal,
    'weaknesses': weaknesses,
    'strengths': strengths,
    'knowledgeCorrect': knowledgeCorrect,
    'listeningCorrect': listeningCorrect,
    'answers': answers,
  };

  static LevelQuizResult? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final json = Map<String, dynamic>.from(raw);
    List<String> list(Object? v) =>
        v is List ? v.whereType<String>().toList(growable: false) : const [];
    final rawAnswers = json['answers'];
    return LevelQuizResult(
      score: (json['score'] as num?)?.toDouble() ?? 0,
      level: (json['level'] as num?)?.toInt() ?? 1,
      goal: json['goal'] as String?,
      weaknesses: list(json['weaknesses']),
      strengths: list(json['strengths']),
      knowledgeCorrect: (json['knowledgeCorrect'] as num?)?.toInt() ?? 0,
      listeningCorrect: (json['listeningCorrect'] as num?)?.toInt() ?? 0,
      answers: rawAnswers is Map
          ? {
              for (final e in rawAnswers.entries)
                if (e.value is num)
                  '${e.key}': [(e.value as num).toInt()]
                else if (e.value is List)
                  '${e.key}': (e.value as List)
                      .whereType<num>()
                      .map((n) => n.toInt())
                      .toList(growable: false),
            }
          : const {},
    );
  }
}

abstract final class LevelQuiz {
  static const String audioDir = 'assets/audio/seviye';

  /// 10 multiple-choice questions followed by 3 listening questions.
  static const List<QuizQuestion> questions = [
    QuizQuestion(
      id: 'hedef',
      kind: QuizKind.profile,
      multi: true,
      prompt: 'Hangi alanda kendini geliştirmek istiyorsun?',
      options: [
        QuizOption('İş sunumları ve toplantılar', tag: 'sunum'),
        QuizOption('Sunuculuk, spikerlik, seslendirme', tag: 'spikerlik'),
        QuizOption('Mülakat ve sınavlar', tag: 'mulakat'),
        QuizOption('Günlük konuşma ve özgüven', tag: 'gunluk'),
        QuizOption('Podcast, YouTube, sosyal medya', tag: 'icerik'),
        QuizOption('Sahne, tiyatro, hitabet', tag: 'sahne'),
      ],
    ),
    QuizQuestion(
      id: 'zorluk',
      kind: QuizKind.profile,
      multi: true,
      prompt: 'Konuşurken en çok neyde zorlanıyorsun?',
      options: [
        QuizOption('Hızlı konuşuyorum, heceleri yutuyorum', tag: 'hiz'),
        QuizOption(
          'Nefesim yetmiyor, cümle ortasında kesiliyorum',
          tag: 'durak',
        ),
        QuizOption('Sesim monoton, tekdüze geliyor', tag: 'tonlama'),
        QuizOption(
          'Bazı sesleri yanlış ya da ağız etkisiyle söylüyorum',
          tag: 'telaffuz',
        ),
        QuizOption('Vurguyu yanlış hecede yapıyorum', tag: 'vurgu'),
        QuizOption('Heyecanlanınca takılıyorum', tag: 'akicilik'),
      ],
    ),
    QuizQuestion(
      id: 'guclu',
      kind: QuizKind.profile,
      multi: true,
      prompt: 'Sence en güçlü yanın hangisi?',
      options: [
        QuizOption('Sesim gür ve net', tag: 'netlik'),
        QuizOption('Akıcı konuşurum', tag: 'akicilik'),
        QuizOption('Kelimeleri doğru telaffuz ederim', tag: 'telaffuz'),
        QuizOption('Sesimi duyguya göre ayarlayabilirim', tag: 'tonlama'),
        QuizOption('Henüz emin değilim'),
      ],
    ),
    QuizQuestion(
      id: 'deneyim',
      kind: QuizKind.profile,
      prompt: 'Daha önce diksiyon eğitimi aldın mı?',
      options: [
        QuizOption('Hiç almadım', points: 0),
        QuizOption('Birkaç video izledim, kendi kendime denedim', points: 1),
        QuizOption('Kurs ya da düzenli eğitim aldım', points: 2),
        QuizOption('Sesimle profesyonel olarak çalışıyorum', points: 3),
      ],
    ),
    QuizQuestion(
      id: 'duzeltme',
      kind: QuizKind.knowledge,
      prompt: '"Hâlâ" kelimesindeki düzeltme işareti (^) neyi gösterir?',
      options: [
        QuizOption('Kelimenin vurgulu okunacağını'),
        QuizOption('Ünlünün uzun okunacağını', correct: true),
        QuizOption('Kelimenin yabancı kökenli olduğunu'),
        QuizOption('Bilmiyorum'),
      ],
    ),
    QuizQuestion(
      id: 'nefes',
      kind: QuizKind.knowledge,
      prompt: 'Diyafram nefesi alırken ne olmalı?',
      options: [
        QuizOption('Omuzlar yukarı kalkmalı'),
        QuizOption('Yalnızca göğüs şişmeli'),
        QuizOption('Karın ve bel çevresi genişlemeli', correct: true),
        QuizOption('Bilmiyorum'),
      ],
    ),
    QuizQuestion(
      id: 'durak',
      kind: QuizKind.knowledge,
      prompt: 'Uzun bir cümleyi okurken nefes nerede alınmalı?',
      options: [
        QuizOption('Nefesim bittiği anda'),
        QuizOption('Anlam bütünlüğünün tamamlandığı duraklarda', correct: true),
        QuizOption('Her kelimeden sonra kısa kısa'),
        QuizOption('Bilmiyorum'),
      ],
    ),
    QuizQuestion(
      id: 'yutma',
      kind: QuizKind.knowledge,
      prompt: '"Geliyorum" yerine "geliyom" demek hangi hatadır?',
      options: [
        QuizOption('Ses yutma (ses düşürme)', correct: true),
        QuizOption('Tonlama hatası'),
        QuizOption('Vurgu hatası'),
        QuizOption('Bilmiyorum'),
      ],
    ),
    QuizQuestion(
      id: 'vurgu',
      kind: QuizKind.knowledge,
      prompt: '"Ankara" kelimesinin vurgusu hangi hecededir?',
      options: [
        QuizOption('An-', correct: true),
        QuizOption('-ka-'),
        QuizOption('-ra'),
        QuizOption('Bilmiyorum'),
      ],
    ),
    QuizQuestion(
      id: 'oz',
      kind: QuizKind.profile,
      prompt: 'Kendi konuşmanı nasıl değerlendirirsin?',
      options: [
        QuizOption('Başlangıç: sık sık takılıyorum', points: 0),
        QuizOption('Orta: anlaşılırım ama eksiklerim var', points: 1),
        QuizOption('İyi: rahat ve düzgün konuşurum', points: 2),
        QuizOption('Çok iyi: sunum yapabilecek düzeydeyim', points: 3),
      ],
    ),
    QuizQuestion(
      id: 'dinleme1',
      kind: QuizKind.listening,
      prompt: 'Dinlediğin cümle hangisiydi?',
      hint: 'Uzun okunan ünlülere dikkat et.',
      audioAsset: '$audioDir/dinleme_1.m4a',
      audioText:
          'Şirketin kârı geçen yıla göre arttı, ancak hâlâ hedefin '
          'altında.',
      options: [
        QuizOption(
          'Şirketin karı geçen yıla göre arttı, ancak hala hedefin '
          'altında.',
        ),
        QuizOption(
          'Şirketin kârı geçen yıla göre arttı, ancak hâlâ hedefin altında.',
          correct: true,
        ),
        QuizOption(
          'Şirketin kârı geçen yıl arttı, ama hâlâ hedefin '
          'üstünde.',
        ),
        QuizOption(
          'Şirketin kârı bu yıl azaldı, ancak hâlâ hedefin '
          'altında.',
        ),
      ],
    ),
    QuizQuestion(
      id: 'dinleme2',
      kind: QuizKind.listening,
      prompt: 'Haberde açıklanan yağış miktarı ne kadardı?',
      hint: 'Kısa bir haber bülteni dinleyeceksin.',
      audioAsset: '$audioDir/dinleme_2.m4a',
      audioText:
          'İzmir\'de dün akşam saatlerinde başlayan sağanak yağış, '
          'gece boyunca etkili oldu. Meteoroloji, metrekareye kırk iki '
          'kilogram yağış düştüğünü açıkladı. Yetkililer, sürücülerin '
          'sabah saatlerinde dikkatli olması gerektiğini vurguladı.',
      options: [
        QuizOption('Metrekareye 24 kilogram'),
        QuizOption('Metrekareye 42 kilogram', correct: true),
        QuizOption('Metrekareye 52 kilogram'),
        QuizOption('Haberde miktar söylenmedi'),
      ],
    ),
    QuizQuestion(
      id: 'dinleme3',
      kind: QuizKind.listening,
      prompt: 'Spiker soruyu hangi kelimeye yöneltti?',
      hint: 'Spikerin vurguladığı kelimeye dikkat et.',
      audioAsset: '$audioDir/dinleme_3.m4a',
      audioText: 'Toplantıya yarın sen mi geleceksin?',
      options: [
        QuizOption('Toplantıya'),
        QuizOption('Yarın'),
        QuizOption('Sen', correct: true),
        QuizOption('Geleceksin'),
      ],
    ),
  ];

  static bool _isCorrect(String id, Map<String, List<int>> answers) {
    final q = questions.firstWhere((q) => q.id == id);
    final chosen = answers[id] ?? const <int>[];
    final index = chosen.isEmpty ? -1 : chosen.first;
    return index >= 0 && index < q.options.length && q.options[index].correct;
  }

  /// Weights (sum = 100): knowledge 45, listening 30, experience 10,
  /// self-assessment 15.
  static LevelQuizResult score(Map<String, List<int>> answers) {
    var knowledgeTotal = 0;
    var knowledgeCorrect = 0;
    var listeningTotal = 0;
    var listeningCorrect = 0;
    var experience = 0;
    var self = 0;
    final goals = <String>[];
    final weaknesses = <String>[];
    final strengths = <String>[];

    for (final q in questions) {
      final chosen = [
        for (final i in answers[q.id] ?? const <int>[])
          if (i >= 0 && i < q.options.length) q.options[i],
      ];
      final option = chosen.isEmpty ? null : chosen.first;
      switch (q.kind) {
        case QuizKind.knowledge:
          knowledgeTotal++;
          if (option?.correct ?? false) knowledgeCorrect++;
        case QuizKind.listening:
          listeningTotal++;
          if (option?.correct ?? false) listeningCorrect++;
        case QuizKind.profile:
          for (final o in chosen) {
            switch (q.id) {
              case 'hedef':
                if (o.tag != null) goals.add(o.tag!);
              case 'zorluk':
                if (o.tag != null) weaknesses.add(o.tag!);
              case 'guclu':
                if (o.tag != null) strengths.add(o.tag!);
              case 'deneyim':
                experience = o.points ?? 0;
              case 'oz':
                self = o.points ?? 0;
            }
          }
      }
    }
    final goal = goals.isEmpty ? null : goals.first;

    // Knowledge questions answered wrong point at extra weaknesses.
    const knowledgeToKey = {
      'duzeltme': 'telaffuz',
      'nefes': 'durak',
      'durak': 'durak',
      'yutma': 'netlik',
      'vurgu': 'vurgu',
    };
    for (final entry in knowledgeToKey.entries) {
      if (!_isCorrect(entry.key, answers) &&
          !weaknesses.contains(entry.value)) {
        weaknesses.add(entry.value);
      }
    }
    if (!_isCorrect('dinleme3', answers) && !weaknesses.contains('tonlama')) {
      weaknesses.add('tonlama');
    }

    double ratio(int a, int b) => b == 0 ? 0 : a / b;
    final score =
        ratio(knowledgeCorrect, knowledgeTotal) * 45 +
        ratio(listeningCorrect, listeningTotal) * 30 +
        experience / 3 * 10 +
        self / 3 * 15;
    final rounded = (score * 10).round() / 10;

    return LevelQuizResult(
      score: rounded,
      level: LevelCalculator.levelFor(rounded),
      goal: goal,
      weaknesses: weaknesses.take(4).toList(growable: false),
      strengths: strengths
          .where((s) => !weaknesses.take(4).contains(s))
          .toList(growable: false),
      knowledgeCorrect: knowledgeCorrect,
      listeningCorrect: listeningCorrect,
      answers: Map.unmodifiable(answers),
    );
  }
}

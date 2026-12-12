import 'package:diksiyon_kocu/core/data/level_calculator.dart';
import 'package:diksiyon_kocu/features/onboarding/level_quiz.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, List<int>> _answersWhere(bool Function(QuizOption o) pick) => {
  for (final q in LevelQuiz.questions)
    q.id: [q.options.indexWhere(pick) < 0 ? 0 : q.options.indexWhere(pick)],
};

void main() {
  test('Quiz has 10 questions and 3 listening questions', () {
    final listening = LevelQuiz.questions
        .where((q) => q.kind == QuizKind.listening)
        .toList();
    expect(LevelQuiz.questions.length - listening.length, 10);
    expect(listening.length, 3);
    for (final q in listening) {
      expect(q.audioAsset, startsWith(LevelQuiz.audioDir));
      expect(q.audioText, isNotEmpty);
    }
    for (final q in LevelQuiz.questions.where(
      (q) => q.kind != QuizKind.profile,
    )) {
      expect(q.options.where((o) => o.correct).length, 1, reason: q.id);
    }
  });

  test('All right answers and top self-assessment give Spiker level', () {
    final answers = {
      for (final q in LevelQuiz.questions)
        q.id: [
          q.kind == QuizKind.profile
              ? (q.options.lastIndexWhere((o) => o.points == 3) >= 0
                    ? q.options.lastIndexWhere((o) => o.points == 3)
                    : 0)
              : q.options.indexWhere((o) => o.correct),
        ],
    };
    final result = LevelQuiz.score(answers);
    expect(result.score, 100);
    expect(result.level, 5);
    expect(result.knowledgeCorrect, 5);
    expect(result.listeningCorrect, 3);
    expect(result.goal, 'sunum');
    expect(result.weaknesses, ['hiz']);
  });

  test('Multi-select questions collect every chosen tag', () {
    final answers = _answersWhere((o) => o.correct);
    answers['zorluk'] = [0, 2, 4];
    answers['hedef'] = [1, 0];
    final result = LevelQuiz.score(answers);
    expect(result.weaknesses.take(3), ['hiz', 'tonlama', 'vurgu']);
    expect(result.goal, 'spikerlik');
    expect(LevelQuiz.questions.where((q) => q.multi).map((q) => q.id), [
      'hedef',
      'zorluk',
      'guclu',
    ]);
  });

  test('Old single-answer JSON still loads', () {
    final back = LevelQuizResult.fromJson({
      'score': 40,
      'level': 1,
      'answers': {
        'hedef': 2,
        'zorluk': [0, 1],
      },
    })!;
    expect(back.answers['hedef'], [2]);
    expect(back.answers['zorluk'], [0, 1]);
  });

  test('Wrong answers lower the level and add weaknesses', () {
    final result = LevelQuiz.score(
      _answersWhere((o) => o.text == 'Bilmiyorum'),
    );
    expect(result.knowledgeCorrect, 0);
    expect(result.level, 1);
    expect(result.weaknesses.length, 4);
  });

  test('Quiz result round-trips through JSON', () {
    final result = LevelQuiz.score(_answersWhere((o) => o.correct));
    final back = LevelQuizResult.fromJson(result.toJson())!;
    expect(back.score, result.score);
    expect(back.level, result.level);
    expect(back.answers, result.answers);
    expect(LevelQuizResult.fromJson(null), isNull);
  });

  group('blendWithQuiz', () {
    const voice = PlacementSummary(
      level: 3,
      levelScore: 64,
      weaknesses: ['vurgu'],
      strengths: ['netlik'],
      scoreAverages: {},
      skippedCount: 0,
    );

    test('without a quiz the voice analysis is unchanged', () {
      expect(
        identical(LevelCalculator.blendWithQuiz(voice, itemCount: 3), voice),
        isTrue,
      );
    });

    test('quiz counts for a quarter of the level', () {
      final blended = LevelCalculator.blendWithQuiz(
        voice,
        itemCount: 3,
        quizScore: 100,
      );
      expect(blended.levelScore, 73);
      expect(blended.level, 4);
      expect(blended.weaknesses, ['vurgu']);
    });

    test('all texts skipped: quiz decides level and weaknesses', () {
      const skipped = PlacementSummary(
        level: 1,
        levelScore: 30,
        weaknesses: ['telaffuz'],
        strengths: [],
        scoreAverages: {},
        skippedCount: 3,
      );
      final blended = LevelCalculator.blendWithQuiz(
        skipped,
        itemCount: 3,
        quizScore: 62,
        quizWeaknesses: ['durak', 'hiz'],
      );
      expect(blended.levelScore, 62);
      expect(blended.level, 3);
      expect(blended.weaknesses, ['durak', 'hiz']);
    });
  });
}

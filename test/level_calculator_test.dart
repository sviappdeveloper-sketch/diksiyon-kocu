import 'package:diksiyon_kocu/core/data/level_calculator.dart';
import 'package:diksiyon_kocu/core/data/models/evaluation_result.dart';
import 'package:flutter_test/flutter_test.dart';

EvaluationResult _makeResult({
  required int overall,
  int telaffuz = 70,
  int vurgu = 70,
  int tonlama = 70,
  int durak = 70,
  int hiz = 70,
  int netlik = 70,
  int akicilik = 70,
}) {
  return EvaluationResult(
    transcript: 'örnek',
    overall: overall,
    scores: EvaluationScores(
      telaffuz: telaffuz,
      vurgu: vurgu,
      tonlama: tonlama,
      durak: durak,
      hiz: hiz,
      netlik: netlik,
      akicilik: akicilik,
    ),
    wpm: 145,
    issues: const [],
    strengths: const [],
    nextSteps: const [],
    summary: 'özet',
  );
}

void main() {
  group('LevelCalculator.levelFor', () {
    test('maps score thresholds according to ARCHITECTURE §6 table', () {
      expect(LevelCalculator.levelFor(0), 1);
      expect(LevelCalculator.levelFor(44), 1);
      expect(LevelCalculator.levelFor(44.9), 1);
      expect(LevelCalculator.levelFor(45), 2);
      expect(LevelCalculator.levelFor(59), 2);
      expect(LevelCalculator.levelFor(60), 3);
      expect(LevelCalculator.levelFor(71), 3);
      expect(LevelCalculator.levelFor(72), 4);
      expect(LevelCalculator.levelFor(83), 4);
      expect(LevelCalculator.levelFor(84), 5);
      expect(LevelCalculator.levelFor(100), 5);
    });
  });

  group('LevelCalculator.rollingAverage', () {
    test('averages only the most recent 20 scores', () {
      final scores = [
        ...List.filled(20, 80),
        ...List.filled(10, 10), // older than 20, must be ignored
      ];
      expect(LevelCalculator.rollingAverage(scores), 80.0);
      expect(LevelCalculator.rollingAverage(const []), 0.0);
    });
  });

  group('LevelCalculator.updateAfterSession', () {
    test('allows at most +1 level jump per day even for high scores', () {
      final first = LevelCalculator.updateAfterSession(
        currentLevel: 1,
        lastLevelUpDate: null,
        recentOverallScores: [90, 90, 90],
        today: '2026-12-11',
      );
      expect(first.level, 2); // capped at +1, not 5
      expect(first.levelScore, 90.0);
      expect(first.lastLevelUpDate, '2026-12-11');

      // Second high session on the same day must NOT level up again.
      final secondSameDay = LevelCalculator.updateAfterSession(
        currentLevel: first.level,
        lastLevelUpDate: first.lastLevelUpDate,
        recentOverallScores: [95, 90, 90, 90],
        today: '2026-12-11',
      );
      expect(secondSameDay.level, 2);
      expect(secondSameDay.lastLevelUpDate, '2026-12-11');

      // Next day can go up +1 step to level 3.
      final nextDay = LevelCalculator.updateAfterSession(
        currentLevel: secondSameDay.level,
        lastLevelUpDate: secondSameDay.lastLevelUpDate,
        recentOverallScores: [95, 95, 90, 90, 90],
        today: '2026-12-12',
      );
      expect(nextDay.level, 3);
      expect(nextDay.lastLevelUpDate, '2026-12-12');
    });

    test('updates level downward immediately when rolling average drops', () {
      final dropped = LevelCalculator.updateAfterSession(
        currentLevel: 4,
        lastLevelUpDate: '2026-12-10',
        recentOverallScores: [50, 52, 48],
        today: '2026-12-11',
      );
      expect(dropped.level, 2);
      expect(dropped.levelScore, 50.0);
      expect(dropped.lastLevelUpDate, '2026-12-10');
    });
  });

  group('LevelCalculator.summarizePlacement', () {
    test(
      'computes level and 3 lowest weakness keys, treating skipped as 30',
      () {
        final results = <EvaluationResult?>[
          _makeResult(
            overall: 70,
            telaffuz: 50,
            vurgu: 55,
            tonlama: 60,
            durak: 80,
            hiz: 85,
            netlik: 90,
            akicilik: 75,
          ),
          _makeResult(
            overall: 80,
            telaffuz: 60,
            vurgu: 65,
            tonlama: 62,
            durak: 82,
            hiz: 88,
            netlik: 92,
            akicilik: 78,
          ),
          null, // skipped -> counts as 30
          _makeResult(
            overall: 75,
            telaffuz: 55,
            vurgu: 60,
            tonlama: 65,
            durak: 84,
            hiz: 86,
            netlik: 88,
            akicilik: 80,
          ),
          _makeResult(
            overall: 75,
            telaffuz: 55,
            vurgu: 60,
            tonlama: 63,
            durak: 84,
            hiz: 86,
            netlik: 90,
            akicilik: 82,
          ),
        ];

        final summary = LevelCalculator.summarizePlacement(results);
        // (70 + 80 + 30 + 75 + 75) / 5 = 66.0 -> Level 3 (Orta)
        expect(summary.levelScore, 66.0);
        expect(summary.level, 3);
        expect(summary.skippedCount, 1);
        expect(summary.weaknesses, ['telaffuz', 'vurgu', 'tonlama']);
        expect(summary.strengths.first, 'netlik');
      },
    );
  });
}

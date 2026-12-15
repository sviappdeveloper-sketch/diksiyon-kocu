import 'models/evaluation_result.dart';

class PlacementSummary {
  const PlacementSummary({
    required this.level,
    required this.levelScore,
    required this.weaknesses,
    required this.strengths,
    required this.scoreAverages,
    required this.skippedCount,
  });

  final int level;
  final double levelScore;
  final List<String> weaknesses;
  final List<String> strengths;
  final Map<String, double> scoreAverages;
  final int skippedCount;
}

class LevelUpdate {
  const LevelUpdate({
    required this.level,
    required this.levelScore,
    required this.lastLevelUpDate,
  });

  final int level;
  final double levelScore;
  final String? lastLevelUpDate;
}

/// Pure Dart level & placement calculation per ARCHITECTURE §6.
abstract final class LevelCalculator {
  static const int rollingWindowSize = 20;
  static const int skippedItemScore = 30;

  static const List<String> scoreKeys = [
    'telaffuz',
    'vurgu',
    'tonlama',
    'durak',
    'hiz',
    'netlik',
    'akicilik',
  ];

  static String labelForScoreKey(String key) {
    return switch (key) {
      'telaffuz' => 'Telaffuz',
      'vurgu' => 'Vurgu',
      'tonlama' => 'Tonlama',
      'durak' => 'Durak',
      'hiz' => 'Hız',
      'netlik' => 'Netlik',
      'akicilik' => 'Akıcılık',
      _ => key,
    };
  }

  /// Maps an overall average score (0..100) to level 1..5 per ARCHITECTURE §6:
  /// 1: 0–44, 2: 45–59, 3: 60–71, 4: 72–83, 5: 84–100.
  static int levelFor(double score) {
    if (score >= 84) return 5;
    if (score >= 72) return 4;
    if (score >= 60) return 3;
    if (score >= 45) return 2;
    return 1;
  }

  /// Computes the rolling average of up to the most recent [window] (default 20)
  /// session overall scores. Expects [recentOverallScores] ordered newest-first.
  static double rollingAverage(
    List<int> recentOverallScores, {
    int window = rollingWindowSize,
  }) {
    if (recentOverallScores.isEmpty || window <= 0) return 0.0;
    final slice = recentOverallScores.take(window).toList(growable: false);
    final sum = slice.fold<int>(0, (acc, value) => acc + value.clamp(0, 100));
    return sum / slice.length;
  }

  /// Calculates the updated level and rolling levelScore after a new session.
  /// Enforces the rule: level can go up at most one step per day ([today]).
  static LevelUpdate updateAfterSession({
    required int currentLevel,
    required String? lastLevelUpDate,
    required List<int> recentOverallScores,
    required String today,
  }) {
    final safeCurrent = currentLevel.clamp(1, 5);
    final avg = rollingAverage(recentOverallScores);
    final targetLevel = levelFor(avg);

    if (targetLevel > safeCurrent) {
      if (lastLevelUpDate == today) {
        return LevelUpdate(
          level: safeCurrent,
          levelScore: avg,
          lastLevelUpDate: lastLevelUpDate,
        );
      }
      return LevelUpdate(
        level: (safeCurrent + 1).clamp(1, 5),
        levelScore: avg,
        lastLevelUpDate: today,
      );
    }

    return LevelUpdate(
      level: targetLevel,
      levelScore: avg,
      lastLevelUpDate: lastLevelUpDate,
    );
  }

  /// Builds a placeholder [EvaluationResult] for a skipped placement item
  /// (counts as 30 overall and 30 across all criteria).
  static EvaluationResult skippedPlacementResult() {
    return const EvaluationResult(
      transcript: '',
      overall: skippedItemScore,
      scores: EvaluationScores(
        telaffuz: skippedItemScore,
        vurgu: skippedItemScore,
        tonlama: skippedItemScore,
        durak: skippedItemScore,
        hiz: skippedItemScore,
        netlik: skippedItemScore,
        akicilik: skippedItemScore,
      ),
      wpm: 0,
      issues: [],
      strengths: [],
      nextSteps: [],
      summary: 'Seviye testinde atlandı.',
    );
  }

  /// Summarizes the 5 placement test results (a `null` entry represents a
  /// skipped item, counting as 30).
  static PlacementSummary summarizePlacement(List<EvaluationResult?> results) {
    if (results.isEmpty) {
      return const PlacementSummary(
        level: 1,
        levelScore: 0,
        weaknesses: ['telaffuz', 'vurgu', 'tonlama'],
        strengths: ['akicilik', 'netlik'],
        scoreAverages: {},
        skippedCount: 0,
      );
    }

    var overallSum = 0;
    var skippedCount = 0;
    final keySums = <String, int>{for (final k in scoreKeys) k: 0};

    for (final result in results) {
      if (result == null) {
        skippedCount++;
        overallSum += skippedItemScore;
        for (final k in scoreKeys) {
          keySums[k] = keySums[k]! + skippedItemScore;
        }
      } else {
        overallSum += result.overall.clamp(0, 100);
        final map = result.scores.toJson();
        for (final k in scoreKeys) {
          // A criterion the phone could not judge counts as the overall.
          keySums[k] = keySums[k]! + (map[k] ?? result.overall.clamp(0, 100));
        }
      }
    }

    final count = results.length;
    final avgOverall = overallSum / count;
    final scoreAverages = <String, double>{
      for (final k in scoreKeys) k: keySums[k]! / count,
    };

    final sortedAsc = List<String>.of(scoreKeys)
      ..sort((a, b) {
        final cmp = scoreAverages[a]!.compareTo(scoreAverages[b]!);
        if (cmp != 0) return cmp;
        return scoreKeys.indexOf(a).compareTo(scoreKeys.indexOf(b));
      });

    final sortedDesc = List<String>.of(scoreKeys)
      ..sort((a, b) {
        final cmp = scoreAverages[b]!.compareTo(scoreAverages[a]!);
        if (cmp != 0) return cmp;
        return scoreKeys.indexOf(a).compareTo(scoreKeys.indexOf(b));
      });

    return PlacementSummary(
      level: levelFor(avgOverall),
      levelScore: avgOverall,
      weaknesses: sortedAsc.take(3).toList(growable: false),
      strengths: sortedDesc.take(2).toList(growable: false),
      scoreAverages: scoreAverages,
      skippedCount: skippedCount,
    );
  }

  /// Weight of the multiple-choice/listening test in the final level when
  /// at least one text was recorded and evaluated.
  static const double quizWeight = 0.25;

  /// Combines the voice analysis with the Seviye Belirleme test.
  /// If every text was skipped the quiz alone decides the level, and its
  /// weaknesses are used.
  static PlacementSummary blendWithQuiz(
    PlacementSummary voice, {
    required int itemCount,
    double? quizScore,
    List<String> quizWeaknesses = const [],
  }) {
    if (quizScore == null) return voice;
    final allSkipped = itemCount > 0 && voice.skippedCount >= itemCount;
    final score = allSkipped
        ? quizScore
        : voice.levelScore * (1 - quizWeight) + quizScore * quizWeight;
    final rounded = (score * 10).round() / 10;
    return PlacementSummary(
      level: levelFor(rounded),
      levelScore: rounded,
      weaknesses: allSkipped && quizWeaknesses.isNotEmpty
          ? quizWeaknesses.take(3).toList(growable: false)
          : voice.weaknesses,
      strengths: voice.strengths,
      scoreAverages: voice.scoreAverages,
      skippedCount: voice.skippedCount,
    );
  }
}

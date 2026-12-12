import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/level_calculator.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/models/diagnosis_report.dart';
import '../../core/data/models/evaluation_result.dart';
import '../../core/data/user_repository.dart';
import 'level_quiz.dart';

typedef SaveMinutesPerDayFn = Future<void> Function(
  String uid,
  int minutesPerDay,
);

typedef CompletePlacementFn = Future<String> Function({
  required String uid,
  required List<({Exercise exercise, EvaluationResult? result})> items,
  required PlacementSummary summary,
  DiagnosisReport? report,
});

final saveMinutesPerDayProvider = Provider<SaveMinutesPerDayFn>((ref) {
  final repo = ref.watch(userRepositoryProvider);
  return repo.saveMinutesPerDay;
});

final completePlacementProvider = Provider<CompletePlacementFn>((ref) {
  final repo = ref.watch(userRepositoryProvider);
  return ({
    required String uid,
    required List<({Exercise exercise, EvaluationResult? result})> items,
    required PlacementSummary summary,
    DiagnosisReport? report,
  }) => repo.completePlacement(
    uid: uid,
    items: items,
    summary: summary,
    report: report,
  );
});

typedef SaveLevelQuizFn = Future<void> Function(
  String uid,
  LevelQuizResult result,
);

final saveLevelQuizProvider = Provider<SaveLevelQuizFn>((ref) {
  final repo = ref.watch(userRepositoryProvider);
  return repo.saveLevelQuiz;
});

/// Result of the Seviye Belirleme test taken in this app session.
class LevelQuizResultNotifier extends Notifier<LevelQuizResult?> {
  @override
  LevelQuizResult? build() => null;

  void set(LevelQuizResult result) => state = result;
}

final levelQuizResultProvider =
    NotifierProvider<LevelQuizResultNotifier, LevelQuizResult?>(
      LevelQuizResultNotifier.new,
    );

typedef SaveAiConsentFn = Future<void> Function(String uid);

final saveAiConsentProvider = Provider<SaveAiConsentFn>((ref) {
  return (uid) => ref.read(userRepositoryProvider).saveAiConsent(uid);
});

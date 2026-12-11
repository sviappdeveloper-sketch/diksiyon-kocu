import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/level_calculator.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/models/diagnosis_report.dart';
import '../../core/data/models/evaluation_result.dart';
import '../../core/data/user_repository.dart';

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
  }) =>
      repo.completePlacement(
        uid: uid,
        items: items,
        summary: summary,
        report: report,
      );
});

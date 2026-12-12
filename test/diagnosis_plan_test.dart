import 'package:diksiyon_kocu/core/data/models/diagnosis_report.dart';
import 'package:diksiyon_kocu/core/data/models/training_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DiagnosisReport parses, sorts by severity and filters modules', () {
    final report = DiagnosisReport.fromJson({
      'headline': 'Başlık',
      'summary': 'Özet',
      'defects': [
        {
          'category': 'hiz',
          'title': 'Hızlı okuma',
          'severity': 'dusuk',
          'examples': ['180 kelime/dk'],
          'explanation': 'a',
          'drill': 'b',
        },
        {
          'category': 'telaffuz',
          'title': 'Yumuşak g',
          'severity': 'yuksek',
          'examples': ['değil → diil'],
          'explanation': 'c',
          'drill': 'd',
        },
      ],
      'strengths': ['Net ses'],
      'gaps': ['Rakam okuma'],
      'focusTags': ['telaffuz', 'hiz', 'durak'],
      'recommendedModuleIds': ['unsuzler', 'yok-boyle-modul', 'durak'],
    }).withKnownModules({'unsuzler', 'durak'});

    expect(report.defects.first.title, 'Yumuşak g');
    expect(report.defects.first.severityLabel, 'Yüksek');
    expect(report.recommendedModuleIds, ['unsuzler', 'durak']);
    expect(DiagnosisReport.fromJson(report.toJson()).defects.length, 2);
  });

  test('DiagnosisReport without headline is rejected', () {
    expect(
      () => DiagnosisReport.fromJson({'summary': 'x'}),
      throwsFormatException,
    );
  });

  test('TrainingPlan drops unknown ids and computes day index', () {
    final plan = TrainingPlan.fromAiJson(
      {
        'weeks': [
          {
            'week': 1,
            'theme': 'Temel',
            'goal': 'g',
            'moduleIds': ['nefes', 'x'],
          },
        ],
        'weekGoal': 'Hedef',
        'days': [
          {
            'day': 1,
            'title': 'Gün 1',
            'lessonIds': ['nefes-1', 'nope'],
            'exerciseIds': ['nefes-1-a', 'nope-a'],
            'minutes': 15,
            'note': 'n',
          },
        ],
      },
      knownModuleIds: {'nefes'},
      knownLessonIds: {'nefes-1'},
      knownExerciseIds: {'nefes-1-a'},
    ).copyWith(weekStartDate: '2026-12-10');

    expect(plan.weeks.single.moduleIds, ['nefes']);
    expect(plan.days.single.exerciseIds, ['nefes-1-a']);
    expect(plan.dayIndexFor('2026-12-10'), 1);
    expect(plan.dayIndexFor('2026-12-16'), 7);
    expect(plan.dayIndexFor('2026-12-17'), 8);
    final restored = TrainingPlan.fromFirestore(plan.toFirestore());
    expect(restored.weekStartDate, '2026-12-10');
    expect(restored.dayFor(1)?.title, 'Gün 1');
  });
}

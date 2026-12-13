import 'package:diksiyon_kocu/core/data/user_repository.dart';
import 'package:diksiyon_kocu/core/notifications/motivation_notifications.dart';
import 'package:diksiyon_kocu/features/progress/progress_screen.dart';
import 'package:flutter_test/flutter_test.dart';

SessionSummary _s(int overall, DateTime at, {bool placement = false}) =>
    SessionSummary(
      createdAt: at,
      exerciseId: 'e',
      lessonId: placement ? 'placement' : 'l1',
      overall: overall,
      scores: {'telaffuz': overall, 'hiz': overall - 10},
      issueWords: const ['Kitap', 'kitap', 'şemsiye'],
    );

void main() {
  test('ProgressStats separates analysis from practice', () {
    final now = DateTime.utc(2026, 12, 12, 12);
    final sessions = [
      // newest first, as Firestore returns them
      _s(80, now),
      _s(70, now.subtract(const Duration(days: 1))),
      _s(50, now.subtract(const Duration(days: 5)), placement: true),
      _s(60, now.subtract(const Duration(days: 5)), placement: true),
    ];
    final stats = ProgressStats.compute(sessions: sessions, now: now);
    expect(stats.practiceCount, 2);
    expect(stats.recentAverage, 75);
    expect(stats.firstAnalysisAverage, 55);
    expect(stats.trend, [70, 80]);
    expect(stats.skillNow['telaffuz'], 75);
    expect(stats.skillStart['telaffuz'], 55);
    expect(stats.topWords.first, 'kitap');
    expect(stats.last7Days.length, 7);
    expect(stats.last7Days.last.count, 1);
    expect(stats.activeDaysThisWeek, 2);
  });

  test('ProgressStats handles no sessions', () {
    final stats = ProgressStats.compute(sessions: const []);
    expect(stats.practiceCount, 0);
    expect(stats.recentAverage, isNull);
    expect(stats.trend, isEmpty);
  });

  test('notification hours follow frequency and stay before the main hour', () {
    const base = NotificationSettings.initial();
    expect(base.copyWith(frequency: NotificationFrequency.once).hours, [19]);
    expect(base.copyWith(frequency: NotificationFrequency.twice).hours, [10, 19]);
    expect(
      base.copyWith(frequency: NotificationFrequency.thrice).hours,
      [9, 13, 19],
    );
    expect(
      base.copyWith(frequency: NotificationFrequency.thrice, hour: 11).hours,
      [9, 11],
    );
    expect(motivationMessages.length, greaterThan(14));
  });
}

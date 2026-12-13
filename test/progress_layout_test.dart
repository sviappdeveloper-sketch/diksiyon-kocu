import 'package:diksiyon_kocu/app/theme.dart';
import 'package:diksiyon_kocu/core/data/models/training_plan.dart';
import 'package:diksiyon_kocu/core/data/models/user_profile.dart';
import 'package:diksiyon_kocu/core/data/user_repository.dart';
import 'package:diksiyon_kocu/features/auth/auth_service.dart';
import 'package:diksiyon_kocu/features/progress/progress_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Auth implements AuthService {
  @override
  Stream<AuthUser?> authStateChanges() =>
      Stream.value(const AuthUser(uid: 'u1'));
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

SessionSummary _s(int overall, DateTime at, {bool placement = false}) =>
    SessionSummary(
      createdAt: at,
      exerciseId: 'e',
      lessonId: placement ? 'placement' : 'l1',
      overall: overall,
      scores: {'telaffuz': overall, 'hiz': overall - 10, 'tonlama': overall},
      issueWords: const ['kitap', 'şemsiye', 'meteoroloji'],
    );

/// Renders the İlerleme tab on small and large phones with the font sizes
/// people actually use, and fails on any "OVERFLOWED" error.
void main() {
  final now = DateTime.now();
  final sessions = [
    for (var i = 0; i < 4; i++) _s(90, now),
    _s(85, now.subtract(const Duration(days: 2))),
    _s(73, now.subtract(const Duration(days: 6)), placement: true),
    _s(73, now.subtract(const Duration(days: 6)), placement: true),
  ];
  final profile = UserProfile(
    uid: 'u1',
    level: 3,
    levelScore: 61,
    weaknesses: const [],
    streak: 128,
    lastPracticeDate: '',
    placementDone: true,
    minutesPerDay: 15,
    dailyAi: const DailyAiUsage.empty(),
    completedLessons: {for (var i = 0; i < 10; i++) 'l$i': '2026-12-12'},
  );
  const plan = TrainingPlan(weeks: [], weekGoal: '', days: [], weekNumber: 1);

  for (final size in const [Size(320, 640), Size(360, 760), Size(412, 915)]) {
    for (final scale in const [1.0, 1.15, 1.3, 1.5, 2.0]) {
      testWidgets(
        'İlerleme fits ${size.width.toInt()} wide at ${scale}x text',
        (t) async {
          t.view.physicalSize = size * 3;
          t.view.devicePixelRatio = 3;
          addTearDown(t.view.reset);
          await t.pumpWidget(
            ProviderScope(
              overrides: [
                authServiceProvider.overrideWithValue(_Auth()),
                currentUserProfileProvider.overrideWith(
                  (ref) => Stream.value(profile),
                ),
                planProvider.overrideWith((ref) => Stream.value(plan)),
                recentSessionsProvider.overrideWith(
                  (ref) => Stream.value(sessions),
                ),
              ],
              child: MaterialApp(
                theme: AppTheme.light,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: const ProgressScreen(),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(find.text('Çalışma serisi'), findsOneWidget);
          expect(t.takeException(), isNull);
          // Scroll to the end so lower cards are laid out too.
          await t.drag(find.byType(ListView), const Offset(0, -3000));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}

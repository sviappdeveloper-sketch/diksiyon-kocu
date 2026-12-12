import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:diksiyon_kocu/core/audio/listening_audio.dart';
import 'package:diksiyon_kocu/core/audio/player_service.dart';
import 'package:diksiyon_kocu/core/audio/recorder_service.dart';
import 'package:diksiyon_kocu/core/audio/tts_service.dart';
import 'package:diksiyon_kocu/core/data/curriculum_repository.dart';
import 'package:diksiyon_kocu/core/data/level_calculator.dart';
import 'package:diksiyon_kocu/core/data/models/curriculum.dart';
import 'package:diksiyon_kocu/core/data/models/diagnosis_report.dart';
import 'package:diksiyon_kocu/core/data/models/evaluation_result.dart';
import 'package:diksiyon_kocu/core/data/models/user_profile.dart';
import 'package:diksiyon_kocu/core/data/user_repository.dart';
import 'package:diksiyon_kocu/features/auth/auth_service.dart';
import 'package:diksiyon_kocu/features/onboarding/level_quiz.dart';
import 'package:diksiyon_kocu/features/onboarding/onboarding_providers.dart';
import 'package:diksiyon_kocu/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'practice_screen_test.dart';

class _MemoryAssetBundle extends CachingAssetBundle {
  _MemoryAssetBundle(this._content);

  final String _content;

  @override
  Future<ByteData> load(String key) {
    final bytes = Uint8List.fromList(utf8.encode(_content));
    return Future.value(ByteData.sublistView(bytes));
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) {
    return Future.value(_content);
  }
}

class _SignedInAuth implements AuthService {
  const _SignedInAuth();

  @override
  Stream<AuthUser?> authStateChanges() => Stream.value(
    const AuthUser(
      uid: 'new-user',
      displayName: 'Yeni Spiker',
      email: 'yeni@sviapp.com',
    ),
  );

  @override
  Future<AuthUser?> signInWithGoogle() async => null;

  @override
  Future<void> signOut() async {}
}

class _FakeListeningAudio implements ListeningAudio {
  final played = <String?>[];
  final prefetched = <String>[];

  @override
  void prefetch(List<ListeningClip> clips) {
    prefetched.addAll(clips.map((c) => c.text));
  }

  @override
  Future<void> play(ListeningClip clip) async {
    played.add(clip.asset);
  }

  @override
  Future<void> stop() async {}
}

void main() {
  testWidgets(
    'New user goes through onboarding, 3-text analysis, report and lands on Bugün',
    (WidgetTester tester) async {
      final rawJson = File(CurriculumRepository.assetPath).readAsStringSync();
      final repo = CurriculumRepository(bundle: _MemoryAssetBundle(rawJson));
      final recorder = FakeRecorderService();
      final player = FakePlayerService();
      final tts = FakeTtsService();
      final permission = FakePermissionService(
        MicrophonePermissionState.granted,
      );

      final profileCtrl = StreamController<UserProfile?>.broadcast();
      addTearDown(profileCtrl.close);

      int? savedMinutes;
      LevelQuizResult? savedQuiz;
      var consentSaved = false;
      final listening = _FakeListeningAudio();
      PlacementSummary? savedSummary;
      int savedItemCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(const _SignedInAuth()),
            currentUserProfileProvider.overrideWith((ref) async* {
              yield UserProfile.initial(uid: 'new-user', placementDone: false);
              yield* profileCtrl.stream;
            }),
            curriculumRepositoryProvider.overrideWithValue(repo),
            recorderServiceProvider.overrideWithValue(recorder),
            playerServiceProvider.overrideWithValue(player),
            ttsServiceProvider.overrideWithValue(tts),
            microphonePermissionProvider.overrideWithValue(permission),
            listeningAudioProvider.overrideWithValue(listening),
            saveAiConsentProvider.overrideWithValue((uid) async {
              consentSaved = true;
            }),
            saveLevelQuizProvider.overrideWithValue((uid, result) async {
              savedQuiz = result;
            }),
            saveMinutesPerDayProvider.overrideWithValue((uid, minutes) async {
              savedMinutes = minutes;
            }),
            completePlacementProvider.overrideWithValue(({
              required String uid,
              required List<({Exercise exercise, EvaluationResult? result})>
              items,
              required PlacementSummary summary,
              DiagnosisReport? report,
            }) async {
              savedItemCount = items.length;
              savedSummary = summary;
              profileCtrl.add(
                UserProfile(
                  uid: uid,
                  level: summary.level,
                  levelScore: summary.levelScore,
                  weaknesses: summary.weaknesses,
                  streak: 1,
                  lastPracticeDate: '2026-12-11',
                  placementDone: true,
                  minutesPerDay: savedMinutes ?? 15,
                  dailyAi: const DailyAiUsage.empty(),
                  lastReportId: 'report-1',
                ),
              );
              return 'report-1';
            }),
            reportProvider.overrideWith(
              (ref, id) => Stream.value(
                SavedReport(
                  id: id,
                  createdAt: DateTime(2026, 12, 11),
                  average: 30,
                  level: 1,
                  scoreAverages: const {'telaffuz': 30, 'vurgu': 30},
                ),
              ),
            ),
            planProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: const DiksiyonKocuApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Page 1 of onboarding.
      expect(find.text("Diksiyon Koçu'na Hoş Geldin"), findsOneWidget);
      await tester.tap(find.text('İleri'));
      await tester.pumpAndSettle();

      // Page 2 of onboarding.
      expect(
        find.textContaining('Sessiz bir ortam ve kulaklık önerilir.'),
        findsOneWidget,
      );
      await tester.tap(find.text('İleri'));
      await tester.pumpAndSettle();

      // Page 3 of onboarding (microphone permission).
      expect(find.text('Mikrofon izni ver'), findsOneWidget);
      await tester.tap(find.text('Mikrofon izni ver'));
      await tester.pumpAndSettle();
      expect(find.text('Mikrofon izni verildi'), findsOneWidget);

      // AI consent is required before continuing.
      final devam = find.widgetWithText(FilledButton, 'Devam');
      expect(tester.widget<FilledButton>(devam).onPressed, isNull);
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(devam).onPressed, isNotNull);

      await tester.tap(devam);
      await tester.pumpAndSettle();

      // Daily time selection.
      expect(find.text('Günde ne kadar çalışabilirsin?'), findsOneWidget);
      await tester.tap(find.text('20 dk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seviye testine geç'));
      await tester.pumpAndSettle();

      expect(savedMinutes, 20);
      expect(consentSaved, isTrue);

      // Seviye Belirleme: 10 questions + 3 one-time listenings.
      await tester.tap(find.text('Teste başla'));
      await tester.pumpAndSettle();
      final total = LevelQuiz.questions.length;
      expect(total, 13);
      // Listening clips are prepared while the questions are answered.
      expect(listening.prefetched.length, 3);
      expect(find.textContaining('çoktan'), findsNothing);
      for (var i = 0; i < total; i++) {
        final q = LevelQuiz.questions[i];
        expect(find.text('Seviye Belirleme (${i + 1}/$total)'), findsOneWidget);
        if (i == 1) {
          // Going back keeps the earlier answer and allows changing it.
          await tester.tap(find.text('Geri'));
          await tester.pumpAndSettle();
          expect(find.text('Seviye Belirleme (1/$total)'), findsOneWidget);
          expect(find.text('Birden fazla seçebilirsin.'), findsOneWidget);
          final next = find.widgetWithText(FilledButton, 'İleri');
          expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
          await tester.tap(find.text(LevelQuiz.questions[0].options[1].text));
          await tester.pumpAndSettle();
          await tester.tap(next);
          await tester.pumpAndSettle();
        }
        if (q.kind == QuizKind.listening) {
          // Options are hidden until the clip has been heard.
          expect(find.text(q.options.first.text), findsNothing);
          await tester.tap(find.text('Dinle (yalnızca 1 kez)'));
          await tester.pumpAndSettle();
          expect(find.text('Dinlendi'), findsOneWidget);
          final replay = find.widgetWithText(FilledButton, 'Dinlendi');
          expect(tester.widget<FilledButton>(replay).onPressed, isNull);
        }
        await tester.ensureVisible(find.text(q.options.first.text));
        await tester.tap(find.text(q.options.first.text));
        await tester.pumpAndSettle();
        await tester.tap(find.text(i + 1 == total ? 'Sonucu gör' : 'İleri'));
        await tester.pumpAndSettle();
      }
      expect(listening.played.length, 3);
      expect(savedQuiz, isNotNull);
      expect(savedQuiz!.answers.length, 13);
      expect(savedQuiz!.answers['hedef'], [0, 1]);
      expect(find.text('Seviyen'), findsOneWidget);
      await tester.tap(find.text('Sesli analize geç'));
      await tester.pumpAndSettle();

      // Analysis intro → 3 texts (skipping each in the test).
      expect(find.text('Seviyeni ve kusurlarını ölçelim'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Analize başla'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Analize başla'));
      await tester.pumpAndSettle();
      for (var i = 1; i <= 3; i++) {
        expect(find.text('Diksiyon Analizi ($i/3)'), findsOneWidget);
        await tester.tap(find.text('Atla'));
        await tester.pumpAndSettle();
      }

      expect(savedItemCount, 3);
      expect(savedSummary, isNotNull);
      // Every text was skipped, so the level test decides the level.
      expect(savedSummary!.level, 1);
      expect(savedSummary!.levelScore, savedQuiz!.score);

      // Report screen.
      expect(find.text('Diksiyon Raporu'), findsOneWidget);
      expect(find.text('Başlangıç'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Ana sayfaya dön'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Ana sayfaya dön'));
      await tester.pumpAndSettle();

      // Bugün main menu.
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Son Diksiyon Analizin'), findsOneWidget);

      // The profile page shows the analysis and offers repeating it.
      await tester.tap(find.byTooltip('Profil'));
      await tester.pumpAndSettle();
      expect(find.text('Son Diksiyon Analizin'), findsOneWidget);
      expect(find.text('Yeniden ölç'), findsOneWidget);
    },
  );
}

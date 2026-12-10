import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:diksiyon_kocu/core/audio/player_service.dart';
import 'package:diksiyon_kocu/core/audio/recorder_service.dart';
import 'package:diksiyon_kocu/core/audio/tts_service.dart';
import 'package:diksiyon_kocu/core/data/curriculum_repository.dart';
import 'package:diksiyon_kocu/core/data/level_calculator.dart';
import 'package:diksiyon_kocu/core/data/models/curriculum.dart';
import 'package:diksiyon_kocu/core/data/models/evaluation_result.dart';
import 'package:diksiyon_kocu/core/data/models/user_profile.dart';
import 'package:diksiyon_kocu/core/data/user_repository.dart';
import 'package:diksiyon_kocu/features/auth/auth_service.dart';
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

void main() {
  testWidgets(
    'New user goes through onboarding, placement test, result screen, and lands on Bugün',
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
            saveMinutesPerDayProvider.overrideWithValue((uid, minutes) async {
              savedMinutes = minutes;
            }),
            completePlacementProvider.overrideWithValue(({
              required String uid,
              required List<({Exercise exercise, EvaluationResult? result})>
                  items,
              required PlacementSummary summary,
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
                ),
              );
            }),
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

      await tester.tap(find.text('Devam'));
      await tester.pumpAndSettle();

      // Daily time selection.
      expect(find.text('Günde ne kadar çalışabilirsin?'), findsOneWidget);
      await tester.tap(find.text('20 dk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seviye Testine Başla'));
      await tester.pumpAndSettle();

      expect(savedMinutes, 20);

      // Placement test runs 1/3 through 3/3 (allow skipping).
      for (var i = 1; i <= 3; i++) {
        expect(find.text('Seviye Testi ($i/3)'), findsOneWidget);
        await tester.tap(find.text('Atla'));
        await tester.pumpAndSettle();
      }

      expect(savedItemCount, 3);
      expect(savedSummary, isNotNull);
      expect(savedSummary!.level, 1);
      expect(savedSummary!.levelScore, 30.0);

      // Placement result screen.
      expect(find.text('Seviye Testi Sonucu'), findsOneWidget);
      expect(find.text('Başlangıç'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Planımı oluştur'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Planımı oluştur'), findsOneWidget);
      await tester.ensureVisible(find.text('Planımı oluştur'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Planımı oluştur'));
      await tester.pumpAndSettle();

      // Lands on Bugün tab with bottom navigation bar.
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('Bugün')),
        findsOneWidget,
      );

      // Profile sheet includes "Seviye testini tekrarla".
      await tester.tap(find.byTooltip('Profil'));
      await tester.pumpAndSettle();
      expect(find.text('Seviye testini tekrarla'), findsOneWidget);
    },
  );
}

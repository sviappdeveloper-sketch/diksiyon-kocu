import 'dart:convert';
import 'dart:io';

import 'package:diksiyon_kocu/core/audio/player_service.dart';
import 'package:diksiyon_kocu/core/audio/recorder_service.dart';
import 'package:diksiyon_kocu/core/audio/tts_service.dart';
import 'package:diksiyon_kocu/core/data/curriculum_repository.dart';
import 'package:diksiyon_kocu/core/data/models/user_profile.dart';
import 'package:diksiyon_kocu/core/data/user_repository.dart';
import 'package:diksiyon_kocu/features/auth/auth_service.dart';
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

class _SignedInFakeAuth implements AuthService {
  const _SignedInFakeAuth();

  @override
  Stream<AuthUser?> authStateChanges() => Stream.value(
    const AuthUser(
      uid: 'u1',
      displayName: 'Deneme Spiker',
      email: 'spiker@sviapp.com',
    ),
  );

  @override
  Future<AuthUser?> signInWithGoogle() async => null;

  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets(
    'Dersler tab lists modules with level chips and opens lesson & breath timer',
    (WidgetTester tester) async {
      final rawJson = File(CurriculumRepository.assetPath).readAsStringSync();
      final repo = CurriculumRepository(bundle: _MemoryAssetBundle(rawJson));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(const _SignedInFakeAuth()),
            currentUserProfileProvider.overrideWith(
              (ref) => Stream.value(
                UserProfile.initial(uid: 'u1', placementDone: true),
              ),
            ),
            curriculumRepositoryProvider.overrideWithValue(repo),
          ],
          child: const DiksiyonKocuApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Dersler tab.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Dersler'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nefes ve Ses Temeli'), findsOneWidget);
      expect(find.text('Artikülasyon Isınması'), findsOneWidget);

      // Scroll down to verify level chip on minLevel > 1 modules (e.g. Kelime Vurgusu, minLevel 2)
      await tester.scrollUntilVisible(
        find.text('Kelime Vurgusu'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Kelime Vurgusu'), findsOneWidget);
      expect(find.text('Seviye 2'), findsWidgets);

      // Scroll back to top so Nefes ve Ses Temeli is fully below the AppBar.
      await tester.drag(find.byType(ListView), const Offset(0, 800));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nefes ve Ses Temeli'));
      await tester.pumpAndSettle();

      // Open Diyafram Nefesi lesson.
      expect(find.text('Diyafram Nefesi'), findsOneWidget);
      await tester.tap(find.text('Diyafram Nefesi'));
      await tester.pumpAndSettle();

      // Verify theory, tips, and exercise type labels.
      expect(find.text('Konu Anlatımı'), findsOneWidget);
      expect(find.text('İpuçları'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Oku'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Alıştırmalar'), findsOneWidget);
      expect(find.text('Nefes'), findsWidgets);
      expect(find.text('Oku'), findsOneWidget);

      // Open breath exercise (90 sec timer).
      await tester.tap(find.text('Nefes').first);
      await tester.pumpAndSettle();

      expect(find.text('01:30'), findsOneWidget);
      expect(find.text('Başlat'), findsOneWidget);

      // Start countdown and advance 2 seconds.
      await tester.tap(find.text('Başlat'));
      await tester.pump();
      expect(find.text('Duraklat'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(find.text('01:28'), findsOneWidget);

      // Pause and verify time stops advancing.
      await tester.tap(find.text('Duraklat'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('01:28'), findsOneWidget);

      // Reset back to 01:30.
      await tester.tap(find.text('Sıfırla'));
      await tester.pump();
      expect(find.text('01:30'), findsOneWidget);
    },
  );

  testWidgets(
    'Non-timer exercise opens practice screen with instruction and text',
    (WidgetTester tester) async {
      final rawJson = File(CurriculumRepository.assetPath).readAsStringSync();
      final repo = CurriculumRepository(bundle: _MemoryAssetBundle(rawJson));
      final recorder = FakeRecorderService();
      final player = FakePlayerService();
      final tts = FakeTtsService();
      final permission = FakePermissionService(
        MicrophonePermissionState.granted,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(const _SignedInFakeAuth()),
            currentUserProfileProvider.overrideWith(
              (ref) => Stream.value(
                UserProfile.initial(uid: 'u1', placementDone: true),
              ),
            ),
            curriculumRepositoryProvider.overrideWithValue(repo),
            recorderServiceProvider.overrideWithValue(recorder),
            playerServiceProvider.overrideWithValue(player),
            ttsServiceProvider.overrideWithValue(tts),
            microphonePermissionProvider.overrideWithValue(permission),
          ],
          child: const DiksiyonKocuApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Dersler'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Nefes ve Ses Temeli'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diyafram Nefesi'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Oku'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Oku'));
      await tester.pumpAndSettle();

      expect(find.text('Yönerge'), findsOneWidget);
      expect(
        find.text('Tek nefeste, acele etmeden ve sesini düşürmeden oku.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Sabah saatlerinde başlayan yağmur, öğleden sonra yerini güneşli ve ılık bir havaya bıraktı.',
        ),
        findsOneWidget,
      );
    },
  );
}

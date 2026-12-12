import 'dart:typed_data';

import 'package:diksiyon_kocu/core/ai/ai_service.dart';
import 'package:diksiyon_kocu/core/audio/player_service.dart';
import 'package:diksiyon_kocu/core/audio/recorder_service.dart';
import 'package:diksiyon_kocu/core/audio/tts_service.dart';
import 'package:diksiyon_kocu/core/data/models/correction_result.dart';
import 'package:diksiyon_kocu/core/data/models/user_profile.dart';
import 'package:diksiyon_kocu/core/data/user_repository.dart';
import 'package:diksiyon_kocu/features/auth/auth_service.dart';
import 'package:diksiyon_kocu/features/corrector/corrector_screen.dart';
import 'package:diksiyon_kocu/features/practice/practice_screen.dart';
import 'package:diksiyon_kocu/features/studio/studio_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'practice_screen_test.dart'
    show
        FakePermissionService,
        FakePlayerService,
        FakeRecorderService,
        FakeTtsService;

class _Auth implements AuthService {
  @override
  Stream<AuthUser?> authStateChanges() =>
      Stream.value(const AuthUser(uid: 'u1'));
  @override
  Future<AuthUser?> signInWithGoogle() async => null;
  @override
  Future<void> signOut() async {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Corrector implements CorrectionService {
  @override
  Future<CorrectionResult> correctExpression({
    required String uid,
    String? text,
    Uint8List? audioBytes,
    int? audioDurationSeconds,
  }) async =>
      CorrectionResult(
        original: 'Yarın yağmur yağacak.',
        corrected: 'Yarın yağmur yağacak.',
        changes: const [],
        anchorVersion: 'Meteoroloji verilerine göre yarın yağış bekleniyor.',
        note: 'Kusursuz.',
        createdAt: DateTime.now(),
        spoken: audioBytes != null,
      );
}

void main() {
  testWidgets('spoken correction, listen, practice and back', (t) async {
    SharedPreferences.setMockInitialValues({});
    final recorder = FakeRecorderService();
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(path: '/home', builder: (c, s) => const Text('home')),
        GoRoute(path: '/ifade', builder: (c, s) => const CorrectorScreen()),
        GoRoute(
          path: '/pratik',
          builder: (c, s) {
            final a = s.extra! as CustomPracticeArgs;
            return PracticeScreen(title: a.title, exercise: a.exercise);
          },
        ),
      ],
    );
    await t.pumpWidget(ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(_Auth()),
        currentUserProfileProvider.overrideWith(
          (ref) => Stream.value(UserProfile.initial(uid: 'u1')),
        ),
        recorderServiceProvider.overrideWithValue(recorder),
        playerServiceProvider.overrideWithValue(FakePlayerService()),
        ttsServiceProvider.overrideWithValue(FakeTtsService()),
        microphonePermissionProvider.overrideWithValue(
          FakePermissionService(MicrophonePermissionState.granted),
        ),
        readAudioBytesProvider.overrideWithValue(
          (_) async => Uint8List.fromList([1, 2, 3]),
        ),
        correctionServiceProvider.overrideWithValue(_Corrector()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await t.pumpAndSettle();
    router.push('/ifade');
    await t.pumpAndSettle();

    await t.tap(find.byIcon(Icons.mic));
    await t.pumpAndSettle();
    recorder.emitElapsed(3);
    await t.pump();
    await t.tap(find.byIcon(Icons.stop));
    await t.pumpAndSettle();
    expect(find.text('Harika, ifaden doğru!'), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.tap(find.byIcon(Icons.volume_up));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);

    await t.ensureVisible(find.text('Şimdi sen oku'));
    await t.pumpAndSettle();
    await t.tap(find.text('Şimdi sen oku'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byType(PracticeScreen), findsOneWidget);

    router.pop();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);

    await t.ensureVisible(find.byIcon(Icons.chevron_right).first);
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.chevron_right).first);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);

    router.pop();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}

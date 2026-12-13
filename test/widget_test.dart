import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:diksiyon_kocu/core/data/curriculum_repository.dart';
import 'package:flutter/services.dart';

import 'package:diksiyon_kocu/core/data/models/user_profile.dart';
import 'package:diksiyon_kocu/core/data/user_repository.dart';
import 'package:diksiyon_kocu/features/auth/auth_service.dart';
import 'package:diksiyon_kocu/app/router.dart';
import 'package:diksiyon_kocu/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:diksiyon_kocu/features/onboarding/onboarding_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

CurriculumRepository _testCurriculum() => CurriculumRepository(
  bundle: _MemoryAssetBundle(
    File(CurriculumRepository.assetPath).readAsStringSync(),
  ),
);

class _FakeAuthService implements AuthService {
  _FakeAuthService({AuthUser? initialUser, this.signInError})
    : _currentUser = initialUser;

  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _currentUser;
  Object? signInError;
  bool signOutCalled = false;

  @override
  Stream<AuthUser?> authStateChanges() async* {
    yield _currentUser;
    yield* _controller.stream;
  }

  @override
  Future<AuthUser?> signInWithGoogle() async {
    if (signInError != null) {
      throw signInError!;
    }
    const user = AuthUser(
      uid: 'test-uid',
      displayName: 'Test Spiker',
      email: 'test@sviapp.com',
    );
    _currentUser = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<void> signOut() async {
    signOutCalled = true;
    _currentUser = null;
    _controller.add(null);
  }

  Future<void> dispose() => _controller.close();
}

void main() {
  testWidgets('Signed-out user sees login screen and can sign in', (
    WidgetTester tester,
  ) async {
    final fakeAuth = _FakeAuthService();
    addTearDown(fakeAuth.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(fakeAuth),
          curriculumRepositoryProvider.overrideWithValue(_testCurriculum()),
          currentUserProfileProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const DiksiyonKocuApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Splash → Ana menü with guest tour, Google and e-mail options.
    expect(find.text('Gezinmek istiyorum'), findsOneWidget);
    expect(find.text('E-posta ile üye ol'), findsOneWidget);
    // Sign in with Apple is offered only on Apple platforms.
    expect(find.text('Apple ile giriş yap'), findsNothing);
    expect(find.text('Diksiyon Koçu'), findsOneWidget);
    expect(
      find.text('Sesini bir spiker gibi kullanmayı öğren.'),
      findsOneWidget,
    );
    expect(find.text('Google ile giriş yap'), findsOneWidget);

    await tester.ensureVisible(find.text('Google ile giriş yap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google ile giriş yap'));
    await tester.pumpAndSettle();

    // No profile document yet → treated as a new user (#21).
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('Login screen displays Turkish error when sign-in fails', (
    WidgetTester tester,
  ) async {
    final fakeAuth = _FakeAuthService(
      signInError: const AuthException('Bağlantı hatası oluştu.'),
    );
    addTearDown(fakeAuth.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(fakeAuth),
          curriculumRepositoryProvider.overrideWithValue(_testCurriculum()),
          currentUserProfileProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const DiksiyonKocuApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Google ile giriş yap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google ile giriş yap'));
    await tester.pumpAndSettle();

    expect(find.text('Bağlantı hatası oluştu.'), findsOneWidget);
  });

  testWidgets(
    'Signed-in user navigates 4 Turkish tabs and returns to login on sign-out',
    (WidgetTester tester) async {
      final fakeAuth = _FakeAuthService(
        initialUser: const AuthUser(
          uid: 'uid-1',
          displayName: 'Ayşe Yılmaz',
          email: 'ayse@sviapp.com',
        ),
      );
      addTearDown(fakeAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(fakeAuth),
            curriculumRepositoryProvider.overrideWithValue(_testCurriculum()),
            currentUserProfileProvider.overrideWith(
              (ref) => Stream.value(
                UserProfile.initial(uid: 'uid-1', placementDone: true),
              ),
            ),
          ],
          child: const DiksiyonKocuApp(),
        ),
      );
      await tester.pumpAndSettle();

      final navBar = find.byType(NavigationBar);
      expect(navBar, findsOneWidget);

      for (final label in ['Bugün', 'Dersler', 'Stüdyo', 'İlerleme']) {
        expect(
          find.descendant(of: navBar, matching: find.text(label)),
          findsOneWidget,
        );
      }

      for (final label in ['Dersler', 'Stüdyo', 'İlerleme', 'Bugün']) {
        await tester.tap(
          find.descendant(of: navBar, matching: find.text(label)),
        );
        try {
          await tester.pumpAndSettle(
            const Duration(milliseconds: 100),
            EnginePhase.sendSemanticsUpdate,
            const Duration(seconds: 5),
          );
        } catch (_) {
          // ignore: avoid_print
          print(
            'SETTLE-DEBUG tab=$label '
            'spinners=${find.byType(CircularProgressIndicator).evaluate().length} '
            'linear=${find.byType(LinearProgressIndicator).evaluate().length} '
            'transient=${tester.binding.transientCallbackCount}',
          );
          rethrow;
        }

        expect(
          find.descendant(of: find.byType(AppBar), matching: find.text(label)),
          findsOneWidget,
        );
      }

      // Open the profile page and sign out.
      await tester.tap(find.byTooltip('Profil'));
      await tester.pumpAndSettle();

      expect(find.text('Ayşe Yılmaz'), findsOneWidget);
      expect(find.text('Ayarlar'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Hesabı sil'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(find.text('Çıkış yap'));
      await tester.pumpAndSettle();
      expect(find.text('Çıkış yap'), findsOneWidget);
      expect(find.text('Hesabı sil'), findsOneWidget);

      await tester.tap(find.text('Çıkış yap'));
      await tester.pumpAndSettle();

      expect(fakeAuth.signOutCalled, isTrue);
      expect(find.text('Google ile giriş yap'), findsOneWidget);
    },
  );

  testWidgets('Practice/feedback pages without data do not crash', (
    WidgetTester tester,
  ) async {
    final fakeAuth = _FakeAuthService(
      initialUser: const AuthUser(uid: 'uid-1'),
    );
    addTearDown(fakeAuth.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(fakeAuth),
          curriculumRepositoryProvider.overrideWithValue(_testCurriculum()),
          currentUserProfileProvider.overrideWith(
            (ref) => Stream.value(
              UserProfile.initial(uid: 'uid-1', placementDone: true),
            ),
          ),
        ],
        child: const DiksiyonKocuApp(),
      ),
    );
    await tester.pumpAndSettle();
    final router = ProviderScope.containerOf(
      tester.element(find.byType(DiksiyonKocuApp)),
    ).read(appRouterProvider);

    for (final path in ['/pratik', '/feedback']) {
      router.push(path);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Bu sayfa yeniden açılamadı. Lütfen önceki ekrandan '
          'tekrar dene.'), findsOneWidget);
      await tester.tap(find.text('Geri dön'));
      await tester.pumpAndSettle();
    }
  });
}

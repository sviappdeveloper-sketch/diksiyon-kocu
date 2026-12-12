import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/data/models/user_profile.dart';
import '../core/data/user_repository.dart';
import '../features/auth/auth_service.dart';
import '../features/auth/email_auth_screen.dart';
import '../features/auth/main_menu_screen.dart';
import '../features/auth/profile_avatar_button.dart';
import '../features/lessons/lesson_screen.dart';
import '../features/lessons/lessons_screen.dart';
import '../features/lessons/module_lessons_screen.dart';
import '../features/legal/legal_screen.dart';
import '../features/onboarding/level_quiz_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/corrector/corrector_screen.dart';
import '../features/home/home_screen.dart';
import '../features/onboarding/report_screen.dart';
import '../features/onboarding/placement_test_screen.dart';
import '../features/practice/exercise_screen.dart';
import '../features/practice/feedback_screen.dart';
import '../features/practice/practice_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/studio/studio_screen.dart';
import '../features/tour/tour_screen.dart';

/// Last `extra` per route type. On a device `extra` can be missing when a
/// page is rebuilt (it was a `state.extra!` crash: "Null check operator
/// used on a null value"), so we fall back to the last value seen.
final Map<Type, Object> _lastExtras = {};

T? _rememberExtra<T extends Object>(Object? extra) {
  if (extra is T) {
    _lastExtras[T] = extra;
    return extra;
  }
  final last = _lastExtras[T];
  return last is T ? last : null;
}

/// Shown instead of a crash when a page lost its data.
class _LostPageScreen extends StatelessWidget {
  const _LostPageScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.refresh, size: 48),
              const SizedBox(height: 12),
              const Text(
                'Bu sayfa yeniden açılamadı. Lütfen önceki ekrandan tekrar dene.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.canPop()
                    ? context.pop()
                    : context.go('/bugun'),
                child: const Text('Geri dön'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AsyncValue<AuthUser?>>(authStateProvider, (_, _) {
    refreshNotifier.refresh();
  });
  ref.listen<AsyncValue<UserProfile?>>(currentUserProfileProvider, (_, _) {
    refreshNotifier.refresh();
  });
  ref.onDispose(refreshNotifier.dispose);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final location = state.matchedLocation;
      // The intro and the legal pages are always reachable.
      if (location == '/' || location.startsWith('/yasal/')) return null;

      final authState = ref.read(authStateProvider);
      if (authState.isLoading && !authState.hasValue) {
        return null;
      }

      final isSignedIn = authState.value != null;
      const guestPages = {'/menu', '/tur', '/eposta'};
      final isGuestPage = guestPages.contains(location);

      if (!isSignedIn) {
        return isGuestPage ? null : '/menu';
      }

      final profileState = ref.read(currentUserProfileProvider);
      if (profileState.isLoading && !profileState.hasValue) {
        return null;
      }
      final profile = profileState.value;
      final isOnOnboardingFlow =
          location == '/onboarding' ||
          location == '/seviye-testi' ||
          location == '/placement' ||
          location.startsWith('/rapor/');

      // A signed-in user without a profile document (first write failed or
      // not created yet) is treated as new: send them to onboarding (#21).
      if (profile == null || !profile.placementDone) {
        return isOnOnboardingFlow ? null : '/onboarding';
      }

      if (isGuestPage || location == '/onboarding') {
        return '/bugun';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
      GoRoute(
        path: '/menu',
        builder: (context, state) => const MainMenuScreen(),
      ),
      GoRoute(path: '/tur', builder: (context, state) => const TourScreen()),
      GoRoute(
        path: '/eposta',
        builder: (context, state) => EmailAuthScreen(
          signUp: state.uri.queryParameters['mod'] != 'giris',
        ),
      ),
      GoRoute(
        path: '/yasal/:doc',
        builder: (context, state) =>
            LegalScreen(doc: state.pathParameters['doc']!),
      ),
      GoRoute(
        path: '/seviye-testi',
        builder: (context, state) => const LevelQuizScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/placement',
        builder: (context, state) => const PlacementTestScreen(),
      ),
      GoRoute(
        path: '/pratik',
        builder: (context, state) {
          final args = _rememberExtra<CustomPracticeArgs>(state.extra);
          if (args == null) return const _LostPageScreen();
          return PracticeScreen(title: args.title, exercise: args.exercise);
        },
      ),
      GoRoute(
        path: '/ifade',
        builder: (context, state) => const CorrectorScreen(),
      ),
      GoRoute(
        path: '/rapor/:id',
        builder: (context, state) =>
            ReportScreen(reportId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/exercise/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return ExerciseScreen(exerciseId: id);
        },
      ),
      GoRoute(
        path: '/feedback',
        builder: (context, state) {
          final args = _rememberExtra<FeedbackScreenArgs>(state.extra);
          if (args == null) return const _LostPageScreen();
          return FeedbackScreen(args: args);
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/bugun',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dersler',
                builder: (context, state) => const LessonsScreen(),
                routes: [
                  GoRoute(
                    path: 'modul/:moduleId',
                    builder: (context, state) {
                      final moduleId = state.pathParameters['moduleId']!;
                      return ModuleLessonsScreen(moduleId: moduleId);
                    },
                  ),
                  GoRoute(
                    path: 'ders/:lessonId',
                    builder: (context, state) {
                      final lessonId = state.pathParameters['lessonId']!;
                      return LessonScreen(lessonId: lessonId);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/studyo',
                builder: (context, state) => const StudioScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/ilerleme',
                builder: (context, state) => const _TabPlaceholderScreen(
                  title: 'İlerleme',
                  icon: Icons.insights_outlined,
                  description:
                      'Puan grafiklerin, en sık hata yaptığın kelimeler ve '
                      'çalışma serin burada görünecek.',
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});

class _AppShell extends StatelessWidget {
  const _AppShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today), label: 'Bugün'),
          NavigationDestination(icon: Icon(Icons.school), label: 'Dersler'),
          NavigationDestination(icon: Icon(Icons.videocam), label: 'Stüdyo'),
          NavigationDestination(icon: Icon(Icons.insights), label: 'İlerleme'),
        ],
      ),
    );
  }
}

class _TabPlaceholderScreen extends StatelessWidget {
  const _TabPlaceholderScreen({
    required this.title,
    this.icon,
    this.description,
  });

  final String title;
  final IconData? icon;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: const [ProfileAvatarButton()],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: description == null
              ? Text(title, style: theme.textTheme.headlineMedium)
              : Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icon ?? Icons.construction,
                          size: 56,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          description!,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 16),
                        const Chip(label: Text('Yakında')),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

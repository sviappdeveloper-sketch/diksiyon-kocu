import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/data/level_calculator.dart';
import '../core/data/models/user_profile.dart';
import '../core/data/user_repository.dart';
import '../features/auth/auth_service.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/profile_avatar_button.dart';
import '../features/lessons/lesson_screen.dart';
import '../features/lessons/lessons_screen.dart';
import '../features/lessons/module_lessons_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/onboarding/placement_result_screen.dart';
import '../features/onboarding/placement_test_screen.dart';
import '../features/practice/exercise_screen.dart';
import '../features/practice/feedback_screen.dart';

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
    initialLocation: '/bugun',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      if (authState.isLoading && !authState.hasValue) {
        return null;
      }

      final isSignedIn = authState.value != null;
      final location = state.matchedLocation;
      final isOnLogin = location == '/giris';

      if (!isSignedIn) {
        return isOnLogin ? null : '/giris';
      }

      final profileState = ref.read(currentUserProfileProvider);
      if (profileState.isLoading && !profileState.hasValue) {
        return null;
      }
      final profile = profileState.value;
      final isOnOnboardingFlow = location == '/onboarding' ||
          location == '/placement' ||
          location == '/placement/result';

      // A signed-in user without a profile document (first write failed or
      // not created yet) is treated as new: send them to onboarding (#21).
      if (profile == null || !profile.placementDone) {
        return isOnOnboardingFlow ? null : '/onboarding';
      }

      if (isOnLogin || location == '/onboarding') {
        return '/bugun';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/giris',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/placement',
        builder: (context, state) => const PlacementTestScreen(),
        routes: [
          GoRoute(
            path: 'result',
            builder: (context, state) {
              final summary = state.extra! as PlacementSummary;
              return PlacementResultScreen(summary: summary);
            },
          ),
        ],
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
          final args = state.extra! as FeedbackScreenArgs;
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
                builder: (context, state) =>
                    const _TabPlaceholderScreen(title: 'Bugün'),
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
                builder: (context, state) =>
                    const _TabPlaceholderScreen(
                  title: 'Stüdyo',
                  icon: Icons.videocam_outlined,
                  description:
                      'Teleprompter ile haber sunumu ve yapay zekânın yazdığı '
                      'haber metinleriyle kamera karşısında prova.',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/ilerleme',
                builder: (context, state) =>
                    const _TabPlaceholderScreen(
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
          NavigationDestination(
            icon: Icon(Icons.today),
            label: 'Bugün',
          ),
          NavigationDestination(
            icon: Icon(Icons.school),
            label: 'Dersler',
          ),
          NavigationDestination(
            icon: Icon(Icons.videocam),
            label: 'Stüdyo',
          ),
          NavigationDestination(
            icon: Icon(Icons.insights),
            label: 'İlerleme',
          ),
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

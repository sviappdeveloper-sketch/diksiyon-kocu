import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return createAppRouter();
});

GoRouter createAppRouter() {
  return GoRouter(
    initialLocation: '/bugun',
    routes: [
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
                builder: (context, state) =>
                    const _TabPlaceholderScreen(title: 'Dersler'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/studyo',
                builder: (context, state) =>
                    const _TabPlaceholderScreen(title: 'Stüdyo'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/ilerleme',
                builder: (context, state) =>
                    const _TabPlaceholderScreen(title: 'İlerleme'),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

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
  const _TabPlaceholderScreen({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
      ),
      body: Center(
        child: Text(
          title,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
      ),
    );
  }
}

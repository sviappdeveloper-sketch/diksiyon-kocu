import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'core/notifications/motivation_notifications.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorWidget.builder = (details) => AppErrorView(details: details);
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const ProviderScope(child: DiksiyonKocuApp()));
}

class DiksiyonKocuApp extends ConsumerWidget {
  const DiksiyonKocuApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    // Loads reminder settings and tops up the schedule on every start.
    ref.listen(notificationSettingsProvider, (_, _) {});

    return MaterialApp.router(
      title: 'Diksiyon Koçu',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
    );
  }
}

/// Replaces Flutter's red error box. Test builds show where the error came
/// from (first lines of our own code in the stack) so a screenshot is enough
/// to find the bug; release builds show only a calm message.
class AppErrorView extends StatelessWidget {
  const AppErrorView({super.key, required this.details});

  final FlutterErrorDetails details;

  static List<String> ownFrames(StackTrace? stack, {int max = 6}) {
    if (stack == null) return const [];
    return stack
        .toString()
        .split('\n')
        .where((l) => l.contains('package:diksiyon_kocu/'))
        .map((l) => l.replaceFirst(RegExp(r'^#\d+\s+'), '').trim())
        .take(max)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final frames = kReleaseMode ? const <String>[] : ownFrames(details.stack);
    return Material(
      color: const Color(0xFFFFF4E5),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Bir şeyler ters gitti',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF7A4100),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Geri dönüp tekrar deneyebilirsin.',
                style: TextStyle(color: Color(0xFF7A4100)),
              ),
              if (!kReleaseMode) ...[
                const SizedBox(height: 12),
                SelectableText(
                  [details.exceptionAsString(), ...frames].join('\n'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontFamily: 'monospace',
                    color: Color(0xFF5A2E00),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai/ai_service.dart';
import '../../core/data/curriculum_repository.dart';
import '../../core/data/level_calculator.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/user_repository.dart';
import '../auth/auth_service.dart';
import '../practice/practice_screen.dart';
import 'onboarding_providers.dart';

/// Diksiyon Analizi: three texts in three formats → defect report (§5b).
class PlacementTestScreen extends ConsumerStatefulWidget {
  const PlacementTestScreen({super.key});

  @override
  ConsumerState<PlacementTestScreen> createState() =>
      _PlacementTestScreenState();
}

class _PlacementTestScreenState extends ConsumerState<PlacementTestScreen> {
  bool _started = false;
  int _currentIndex = 0;
  bool _isFinalizing = false;
  String? _finalError;

  /// Recording path per text; null when the text was skipped. Nothing is
  /// sent to the AI until all three are done, then one call scores them
  /// all and writes the report.
  final List<({Exercise exercise, String? path})> _recordings = [];

  /// Kept after a successful AI call, so a failed save is retried without
  /// spending another AI request.
  PlacementAnalysis? _analysis;

  Future<void> _onStepDone({
    required List<Exercise> items,
    required String? path,
  }) async {
    if (_isFinalizing) return;
    _recordings.add((exercise: items[_currentIndex], path: path));

    if (_currentIndex + 1 < items.length) {
      setState(() => _currentIndex += 1);
      return;
    }
    await _finish(items);
  }

  Future<void> _finish(List<Exercise> items) async {
    setState(() {
      _isFinalizing = true;
      _finalError = null;
    });

    final user = ref.read(authStateProvider).value;
    if (user == null) return;
    final curriculum = await ref.read(curriculumProvider.future);
    final quiz =
        ref.read(levelQuizResultProvider) ??
        ref.read(currentUserProfileProvider).value?.levelQuiz;

    final anyRecorded = _recordings.any((r) => r.path != null);
    if (anyRecorded && _analysis == null) {
      try {
        final readBytes = ref.read(readAudioBytesProvider);
        _analysis = await ref
            .read(diagnosisServiceProvider)
            .analyzePlacement(
              uid: user.uid,
              recordings: [
                for (final r in _recordings)
                  PlacementRecording(
                    exercise: r.exercise,
                    audio: r.path == null ? null : await readBytes(r.path!),
                  ),
              ],
              level: ref.read(currentUserProfileProvider).value?.level ?? 1,
              modules: curriculum.modules,
            );
      } catch (error, stackTrace) {
        developer.log(
          'Placement analysis failed',
          name: 'PlacementTestScreen',
          error: error,
          stackTrace: stackTrace,
        );
        if (!mounted) return;
        setState(() {
          _finalError = error is AiException
              ? error.message
              : 'Kayıtların değerlendirilemedi. İnternet bağlantını kontrol '
                    'edip tekrar dene.';
        });
        return;
      }
    }

    final analysis = _analysis;
    final completed = [
      for (final r in _recordings)
        (exercise: r.exercise, result: analysis?.results[r.exercise.id]),
    ];
    final summary = LevelCalculator.blendWithQuiz(
      LevelCalculator.summarizePlacement(
        completed.map((entry) => entry.result).toList(growable: false),
      ),
      itemCount: completed.length,
      quizScore: quiz?.score,
      quizWeaknesses: quiz?.weaknesses ?? const [],
    );

    try {
      final reportId = await ref.read(completePlacementProvider)(
        uid: user.uid,
        items: List.unmodifiable(completed),
        summary: summary,
        report: analysis?.report,
      );
      if (!mounted) return;
      context.go('/rapor/$reportId');
    } catch (error, stackTrace) {
      developer.log(
        'Failed to save analysis',
        name: 'PlacementTestScreen',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted) return;
      setState(() {
        _finalError = 'Analiz kaydedilemedi. İnternet bağlantını kontrol edip tekrar dene.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final curriculumAsync = ref.watch(curriculumProvider);

    return curriculumAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, _) => Scaffold(
        appBar: AppBar(title: const Text('Diksiyon Analizi')),
        body: Center(
          child: FilledButton(
            onPressed: () => ref.invalidate(curriculumProvider),
            child: const Text('Tekrar dene'),
          ),
        ),
      ),
      data: (curriculum) {
        final items = curriculum.placementTest;
        if (items.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: const Text('Diksiyon Analizi')),
            body: const Center(child: Text('Analiz metni bulunamadı.')),
          );
        }

        if (!_started) {
          return _IntroView(
            items: items,
            onStart: () => setState(() => _started = true),
          );
        }

        if (_isFinalizing) {
          return Scaffold(
            appBar: AppBar(title: const Text('Diksiyon Analizi')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _finalError == null
                    ? const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 16),
                          Text('Koçun kayıtlarını dinliyor…'),
                          SizedBox(height: 4),
                          Text(
                            'Üç kaydın tek seferde puanlanıp raporun '
                            'hazırlanıyor.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_finalError!, textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () => _finish(items),
                            child: const Text('Tekrar dene'),
                          ),
                        ],
                      ),
              ),
            ),
          );
        }

        final exercise = items[_currentIndex];
        final stepLabel = '${_currentIndex + 1}/${items.length}';
        final progress = (_currentIndex + 1) / items.length;
        final stepTitle = exercise.title ?? 'Metin $stepLabel';

        return Scaffold(
          appBar: AppBar(
            title: Text('Diksiyon Analizi ($stepLabel)'),
            actions: [
              TextButton(
                onPressed: () => _onStepDone(items: items, path: null),
                child: const Text('Atla'),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(4),
              child: LinearProgressIndicator(value: progress),
            ),
          ),
          body: Column(
            children: [
              if (_currentIndex > 0)
                _PreviousStepBanner(
                  recorded: _recordings.last.path != null,
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    stepTitle,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              Expanded(
                child: PracticeScreen(
                  key: ValueKey(exercise.id),
                  title: stepTitle,
                  exercise: exercise,
                  lessonId: 'placement',
                  showAppBar: false,
                  onRecordingReady: (path, _) =>
                      _onStepDone(items: items, path: path),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _IntroView extends StatelessWidget {
  const _IntroView({required this.items, required this.onStart});

  final List<Exercise> items;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Diksiyon Analizi')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Seviyeni ve kusurlarını ölçelim',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Üç farklı metni sesli okuyacaksın. Kayıtlar telefonunda alınır; '
              'üçü bitince yapay zekâ hepsini birlikte dinleyip telaffuz, '
              'vurgu, tonlama, durak, hız, netlik ve akıcılığını puanlar ve '
              'kusurlarını gösteren raporunu hazırlar.',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 20),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    leading: Icon(_formatIcon(item.format)),
                    title: Text(item.title ?? item.id),
                    subtitle: Text(item.instruction),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.timer_outlined),
              title: Text('Yaklaşık 3 dakika sürer.'),
            ),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.volume_off_outlined),
              title: Text(
                'Sessiz bir ortam seç, telefonu ağzına 20–30 cm uzakta tut.',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onStart,
              icon: const Icon(Icons.mic),
              label: const Text('Analize başla'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static IconData _formatIcon(String? format) => switch (format) {
    'anlati' => Icons.auto_stories_outlined,
    'haber' => Icons.live_tv_outlined,
    'tekerleme' => Icons.bolt_outlined,
    _ => Icons.record_voice_over_outlined,
  };
}

class _PreviousStepBanner extends StatelessWidget {
  const _PreviousStepBanner({required this.recorded});

  final bool recorded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        recorded
            ? 'Önceki kayıt alındı. Hepsini sonunda birlikte dinleyeceğim.'
            : 'Önceki metni atladın.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
        ),
      ),
    );
  }
}

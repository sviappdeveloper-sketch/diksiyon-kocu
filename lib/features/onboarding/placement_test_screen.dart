import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai/ai_service.dart';
import '../../core/data/curriculum_repository.dart';
import '../../core/data/level_calculator.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/models/diagnosis_report.dart';
import '../../core/data/models/evaluation_result.dart';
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
  EvaluationResult? _lastResult;
  final List<({Exercise exercise, EvaluationResult? result})> _completedItems =
      [];

  Future<void> _onStepDone({
    required List<Exercise> items,
    required EvaluationResult? result,
  }) async {
    if (_isFinalizing) return;
    _completedItems.add((exercise: items[_currentIndex], result: result));

    if (_currentIndex + 1 < items.length) {
      setState(() {
        _lastResult = result;
        _currentIndex += 1;
      });
      return;
    }
    await _finish(items);
  }

  Future<void> _finish(List<Exercise> items) async {
    setState(() {
      _isFinalizing = true;
      _finalError = null;
    });

    final quiz =
        ref.read(levelQuizResultProvider) ??
        ref.read(currentUserProfileProvider).value?.levelQuiz;
    final summary = LevelCalculator.blendWithQuiz(
      LevelCalculator.summarizePlacement(
        _completedItems.map((entry) => entry.result).toList(growable: false),
      ),
      itemCount: _completedItems.length,
      quizScore: quiz?.score,
      quizWeaknesses: quiz?.weaknesses ?? const [],
    );
    final curriculum = await ref.read(curriculumProvider.future);
    final levelName = curriculum.levels
        .firstWhere(
          (l) => l.id == summary.level,
          orElse: () => curriculum.levels.first,
        )
        .name;

    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    DiagnosisReport? report;
    final hasAnyResult = _completedItems.any((e) => e.result != null);
    if (hasAnyResult) {
      try {
        report = await ref
            .read(diagnosisServiceProvider)
            .diagnose(
              uid: user.uid,
              resultsByFormat: {
                for (final e in _completedItems)
                  (e.exercise.format ?? e.exercise.id): e.result,
              },
              average: summary.levelScore,
              levelName: levelName,
              modules: curriculum.modules,
            );
      } catch (error, stackTrace) {
        developer.log(
          'Diagnosis failed; saving scores without AI report',
          name: 'PlacementTestScreen',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    try {
      final reportId = await ref.read(completePlacementProvider)(
        uid: user.uid,
        items: List.unmodifiable(_completedItems),
        summary: summary,
        report: report,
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
                          Text('Raporun hazırlanıyor…'),
                          SizedBox(height: 4),
                          Text('Üç kaydın birlikte inceleniyor.'),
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
                onPressed: () => _onStepDone(items: items, result: null),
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
              if (_lastResult != null)
                _PreviousResultBanner(result: _lastResult!),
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
                  onEvaluationComplete: (result) =>
                      _onStepDone(items: items, result: result),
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
              'Üç farklı metni sesli okuyacaksın. Yapay zekâ her kaydı dinleyip '
              'telaffuz, vurgu, tonlama, durak, hız, netlik ve akıcılığını '
              'puanlayacak; sonunda kusurlarını ve eksiklerini gösteren bir '
              'rapor hazırlayacak.',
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

class _PreviousResultBanner extends StatelessWidget {
  const _PreviousResultBanner({required this.result});

  final EvaluationResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final issues = result.issues.take(2).map((i) => i.word).join(', ');
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Önceki metin: ${result.overall}/100'
        '${issues.isEmpty ? '' : ' · Dikkat: $issues'}',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
        ),
      ),
    );
  }
}

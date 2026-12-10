import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/curriculum_repository.dart';
import '../../core/data/level_calculator.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/models/evaluation_result.dart';
import '../auth/auth_service.dart';
import '../practice/practice_screen.dart';
import 'onboarding_providers.dart';

class PlacementTestScreen extends ConsumerStatefulWidget {
  const PlacementTestScreen({super.key});

  @override
  ConsumerState<PlacementTestScreen> createState() =>
      _PlacementTestScreenState();
}

class _PlacementTestScreenState extends ConsumerState<PlacementTestScreen> {
  int _currentIndex = 0;
  bool _isFinalizing = false;
  final List<({Exercise exercise, EvaluationResult? result})> _completedItems =
      [];

  Future<void> _recordStepAndAdvance({
    required List<Exercise> items,
    required EvaluationResult? result,
  }) async {
    if (_isFinalizing) return;

    final currentExercise = items[_currentIndex];
    _completedItems.add((exercise: currentExercise, result: result));

    if (_currentIndex + 1 < items.length) {
      setState(() {
        _currentIndex += 1;
      });
      return;
    }

    await _finishPlacement();
  }

  Future<void> _finishPlacement() async {
    setState(() {
      _isFinalizing = true;
    });

    final summary = LevelCalculator.summarizePlacement(
      _completedItems.map((entry) => entry.result).toList(growable: false),
    );

    final user = ref.read(authStateProvider).value;
    if (user != null) {
      try {
        await ref.read(completePlacementProvider)(
          uid: user.uid,
          items: List.unmodifiable(_completedItems),
          summary: summary,
        );
      } catch (error, stackTrace) {
        developer.log(
          'Failed to save placement test results',
          name: 'PlacementTestScreen',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    if (!mounted) return;
    context.go('/placement/result', extra: summary);
  }

  @override
  Widget build(BuildContext context) {
    final curriculumAsync = ref.watch(curriculumProvider);

    return curriculumAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => Scaffold(
        appBar: AppBar(title: const Text('Seviye Testi')),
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
            appBar: AppBar(title: const Text('Seviye Testi')),
            body: const Center(child: Text('Seviye testi maddesi bulunamadı.')),
          );
        }

        if (_isFinalizing) {
          return Scaffold(
            appBar: AppBar(title: const Text('Seviye Testi')),
            body: const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Seviyen hesaplanıyor…'),
                ],
              ),
            ),
          );
        }

        final exercise = items[_currentIndex];
        final stepLabel = '${_currentIndex + 1}/${items.length}';
        final progress = (_currentIndex + 1) / items.length;

        return Scaffold(
          appBar: AppBar(
            title: Text('Seviye Testi ($stepLabel)'),
            actions: [
              TextButton(
                onPressed: () => _recordStepAndAdvance(
                  items: items,
                  result: null,
                ),
                child: const Text('Atla'),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(4),
              child: LinearProgressIndicator(value: progress),
            ),
          ),
          body: PracticeScreen(
            key: ValueKey(exercise.id),
            title: 'Seviye Testi ($stepLabel)',
            exercise: exercise,
            lessonId: 'placement',
            showAppBar: false,
            onEvaluationComplete: (result) => _recordStepAndAdvance(
              items: items,
              result: result,
            ),
          ),
        );
      },
    );
  }
}

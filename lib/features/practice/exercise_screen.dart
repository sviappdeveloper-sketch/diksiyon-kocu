import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/curriculum_repository.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/user_repository.dart';
import '../auth/auth_service.dart';
import '../lessons/lesson_completion.dart';
import '../lessons/lesson_icons.dart';
import 'dual_timer.dart';
import 'practice_screen.dart';

class ExerciseScreen extends ConsumerWidget {
  const ExerciseScreen({super.key, required this.exerciseId});

  final String exerciseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final curriculumAsync = ref.watch(curriculumProvider);

    return curriculumAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => Scaffold(
        appBar: AppBar(title: const Text('Alıştırma')),
        body: const Center(child: Text('Alıştırma yüklenemedi.')),
      ),
      data: (curriculum) {
        final exercise = curriculum.exerciseById(exerciseId);
        if (exercise == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Alıştırma')),
            body: const Center(child: Text('Alıştırma bulunamadı.')),
          );
        }

        final lesson = curriculum.lessonOfExercise(exerciseId);
        final title = lesson?.title ?? exercise.type.labelTr;

        if (exercise.type == ExerciseType.breath ||
            exercise.type == ExerciseType.warmup) {
          return _TimedExerciseScreen(
            title: title,
            exercise: exercise,
            lesson: lesson,
          );
        }

        return PracticeScreen(
          title: title,
          exercise: exercise,
          lessonId: lesson?.id,
        );
      },
    );
  }
}

class _TimedExerciseScreen extends ConsumerStatefulWidget {
  const _TimedExerciseScreen({
    required this.title,
    required this.exercise,
    this.lesson,
  });

  final String title;
  final Exercise exercise;
  final Lesson? lesson;

  @override
  ConsumerState<_TimedExerciseScreen> createState() =>
      _TimedExerciseScreenState();
}

class _TimedExerciseScreenState extends ConsumerState<_TimedExerciseScreen> {
  Timer? _timer;
  late int _totalSeconds;
  int _elapsedSeconds = 0;
  bool _isRunning = false;
  bool _completing = false;

  int get _remainingSeconds => _totalSeconds - _elapsedSeconds;
  bool get _isCompleted => _elapsedSeconds >= _totalSeconds;

  @override
  void initState() {
    super.initState();
    _totalSeconds = (widget.exercise.durationSec ?? 60).clamp(1, 3600);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startOrPause() => _isRunning ? _pause() : _start();

  void _start() {
    if (_isCompleted) setState(() => _elapsedSeconds = 0);
    _timer?.cancel();
    setState(() => _isRunning = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _elapsedSeconds += 1);
      if (_isCompleted) {
        timer.cancel();
        setState(() => _isRunning = false);
        _markDone();
      }
    });
  }

  void _markDone() {
    try {
      final user = ref.read(authStateProvider).value;
      if (user == null) return;
      unawaited(
        ref
            .read(userRepositoryProvider)
            .markExerciseDone(user.uid, widget.exercise.id)
            .catchError((_) {}),
      );
    } catch (_) {
      // Program ticking is best-effort.
    }
  }

  void _pause() {
    _timer?.cancel();
    setState(() => _isRunning = false);
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _isRunning = false;
      _elapsedSeconds = 0;
    });
  }

  Exercise? get _nextExercise {
    final exercises = widget.lesson?.exercises ?? const <Exercise>[];
    final i = exercises.indexWhere((e) => e.id == widget.exercise.id);
    if (i < 0 || i + 1 >= exercises.length) return null;
    return exercises[i + 1];
  }

  Future<void> _completeLesson() async {
    final lesson = widget.lesson;
    if (lesson == null) {
      context.pop();
      return;
    }
    setState(() => _completing = true);
    final ok = await completeLesson(context, ref, lesson);
    if (!mounted) return;
    setState(() => _completing = false);
    if (ok && context.canPop()) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final next = _nextExercise;

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  avatar: Icon(
                    exerciseTypeIcon(widget.exercise.type),
                    size: 18,
                  ),
                  label: Text(widget.exercise.type.labelTr),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    widget.exercise.instruction,
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              DualTimer(
                elapsedSeconds: _elapsedSeconds,
                totalSeconds: _totalSeconds,
                statusText: _isCompleted
                    ? 'Tamamlandı!'
                    : _isRunning
                    ? 'Devam ediyor'
                    : 'Hazır',
                highlightStatus: _isCompleted,
              ),
              const SizedBox(height: 28),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _startOrPause,
                    icon: Icon(_isRunning ? Icons.pause : Icons.play_arrow),
                    label: Text(
                      _isRunning
                          ? 'Duraklat'
                          : _isCompleted
                          ? 'Tekrar başlat'
                          : _remainingSeconds < _totalSeconds
                          ? 'Devam et'
                          : 'Başlat',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _reset,
                    icon: const Icon(Icons.replay),
                    label: const Text('Sıfırla'),
                  ),
                ],
              ),
              if (_isCompleted) ...[
                const SizedBox(height: 24),
                if (next != null) ...[
                  FilledButton.icon(
                    onPressed: () =>
                        context.pushReplacement('/exercise/${next.id}'),
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('Sonraki alıştırma'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _completing ? null : _completeLesson,
                    icon: const Icon(Icons.task_alt),
                    label: const Text('Dersi tamamla'),
                  ),
                ] else
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: _completing ? null : _completeLesson,
                    icon: const Icon(Icons.task_alt),
                    label: const Text('Dersi tamamla'),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

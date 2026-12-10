import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/curriculum_repository.dart';
import '../../core/data/models/curriculum.dart';
import '../lessons/lesson_icons.dart';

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
          return _TimedExerciseScreen(title: title, exercise: exercise);
        }

        return _PlaceholderExerciseScreen(title: title, exercise: exercise);
      },
    );
  }
}

class _TimedExerciseScreen extends StatefulWidget {
  const _TimedExerciseScreen({
    required this.title,
    required this.exercise,
  });

  final String title;
  final Exercise exercise;

  @override
  State<_TimedExerciseScreen> createState() => _TimedExerciseScreenState();
}

class _TimedExerciseScreenState extends State<_TimedExerciseScreen> {
  Timer? _timer;
  late int _totalSeconds;
  late int _remainingSeconds;
  bool _isRunning = false;

  @override
  void initState() {
    super.initState();
    _totalSeconds = (widget.exercise.durationSec ?? 60).clamp(1, 3600);
    _remainingSeconds = _totalSeconds;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startOrPause() {
    if (_isRunning) {
      _pause();
    } else {
      _start();
    }
  }

  void _start() {
    if (_remainingSeconds <= 0) {
      setState(() {
        _remainingSeconds = _totalSeconds;
      });
    }
    _timer?.cancel();
    setState(() {
      _isRunning = true;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _remainingSeconds = 0;
          _isRunning = false;
        });
      } else {
        setState(() {
          _remainingSeconds -= 1;
        });
      }
    });
  }

  void _pause() {
    _timer?.cancel();
    setState(() {
      _isRunning = false;
    });
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _isRunning = false;
      _remainingSeconds = _totalSeconds;
    });
  }

  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final progress = _remainingSeconds / _totalSeconds;
    final isCompleted = _remainingSeconds == 0;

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
              const SizedBox(height: 36),
              Center(
                child: SizedBox(
                  width: 220,
                  height: 220,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 220,
                        height: 220,
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 12,
                          backgroundColor: colorScheme.surfaceContainerHighest,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _formatTime(_remainingSeconds),
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isCompleted
                                ? 'Tamamlandı!'
                                : _isRunning
                                    ? 'Devam ediyor'
                                    : 'Hazır',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: isCompleted
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                              fontWeight: isCompleted
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 36),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _startOrPause,
                    icon: Icon(_isRunning ? Icons.pause : Icons.play_arrow),
                    label: Text(
                      _isRunning
                          ? 'Duraklat'
                          : isCompleted
                              ? 'Tekrar başlat'
                              : _remainingSeconds < _totalSeconds
                                  ? 'Devam et'
                                  : 'Başlat',
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: _reset,
                    icon: const Icon(Icons.replay),
                    label: const Text('Sıfırla'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaceholderExerciseScreen extends StatelessWidget {
  const _PlaceholderExerciseScreen({
    required this.title,
    required this.exercise,
  });

  final String title;
  final Exercise exercise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  avatar: Icon(exerciseTypeIcon(exercise.type), size: 18),
                  label: Text(exercise.type.labelTr),
                ),
                if (exercise.durationSec != null)
                  Chip(label: Text('${exercise.durationSec} sn')),
                if (exercise.targetWpm != null)
                  Chip(label: Text('Hedef: ${exercise.targetWpm} kelime/dk')),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Yönerge',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              exercise.instruction,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
            ),
            if (exercise.text != null && exercise.text!.isNotEmpty) ...[
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    exercise.text!,
                    style: theme.textTheme.titleMedium?.copyWith(height: 1.6),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.mic_none, color: colorScheme.onSurfaceVariant),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Ses kaydı ve yapay zekâ değerlendirmesi bir sonraki adımda eklenecek.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

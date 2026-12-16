import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai/ai_service.dart';
import '../../core/audio/local_scorer.dart';
import '../../core/audio/player_service.dart';
import '../../core/audio/recorder_service.dart';
import '../../core/audio/tts_service.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/models/evaluation_result.dart';
import '../../core/data/user_repository.dart';
import '../auth/auth_service.dart';
import '../lessons/lesson_icons.dart';
import 'feedback_screen.dart';
import 'dual_timer.dart';

typedef ReadAudioBytesFn = Future<Uint8List> Function(String path);
typedef SaveSessionFn = Future<void> Function({
  required String uid,
  required String exerciseId,
  String? lessonId,
  required String type,
  required EvaluationResult result,
});

typedef LocalScoreFn = Future<EvaluationResult?> Function(
  Uint8List wav,
  Exercise exercise,
);

/// On-device scoring; overridable in tests.
final localScoreProvider = Provider<LocalScoreFn>((ref) {
  return LocalScorer.scoreWav;
});

final readAudioBytesProvider = Provider<ReadAudioBytesFn>((ref) {
  return (String path) => File(path).readAsBytes();
});

final saveSessionProvider = Provider<SaveSessionFn>((ref) {
  final repo = ref.watch(userRepositoryProvider);
  return ({
    required String uid,
    required String exerciseId,
    String? lessonId,
    required String type,
    required EvaluationResult result,
  }) => repo.saveSession(
    uid: uid,
    exerciseId: exerciseId,
    lessonId: lessonId,
    type: type,
    result: result,
  );
});

class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({
    super.key,
    required this.title,
    required this.exercise,
    this.lessonId,
    this.showAppBar = true,
    this.onEvaluationComplete,
    this.onRecordingReady,
  });

  final String title;
  final Exercise exercise;
  final String? lessonId;
  final bool showAppBar;
  final Future<void> Function(EvaluationResult result)? onEvaluationComplete;

  /// When set, the screen only records: the recording is handed over
  /// instead of being sent to the coach (Diksiyon Analizi sends all
  /// recordings together in one AI call).
  final Future<void> Function(String path, int seconds)? onRecordingReady;

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  StreamSubscription<int>? _elapsedSub;
  StreamSubscription<double>? _amplitudeSub;
  StreamSubscription<String?>? _autoStopSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<bool>? _speakingSub;

  bool _isRecording = false;
  bool _isPlaying = false;
  bool _isSpeaking = false;
  bool _isEvaluating = false;
  bool _hasListened = false;
  bool _permissionDenied = false;
  bool _permissionPermanentlyDenied = false;

  int _elapsedSeconds = 0;
  double _amplitude = 0.0;
  String? _recordedPath;
  String? _errorMessage;

  bool get _requiresListenFirst =>
      widget.exercise.type == ExerciseType.repeat &&
      (widget.exercise.text?.trim().isNotEmpty ?? false);

  bool get _canRecord => !_requiresListenFirst || _hasListened;

  int? get _freeTargetSeconds => widget.exercise.type == ExerciseType.free
      ? (widget.exercise.durationSec ?? 30)
      : null;

  late final RecorderService _recorder;
  late final PlayerService _player;
  late final TtsService _tts;

  @override
  void initState() {
    super.initState();
    _recorder = ref.read(recorderServiceProvider);
    _player = ref.read(playerServiceProvider);
    _tts = ref.read(ttsServiceProvider);
    final recorder = _recorder;
    final player = _player;
    final tts = _tts;

    _elapsedSub = recorder.elapsedSecondsStream.listen((seconds) {
      if (!mounted) return;
      setState(() {
        _elapsedSeconds = seconds;
      });
    });

    _amplitudeSub = recorder.amplitudeStream.listen((value) {
      if (!mounted) return;
      setState(() {
        _amplitude = value;
      });
    });

    _autoStopSub = recorder.autoStoppedPathStream.listen((path) {
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _amplitude = 0.0;
        _recordedPath = path;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maksimum kayıt süresine (90 sn) ulaşıldı.'),
        ),
      );
    });

    _playingSub = player.isPlayingStream.listen((playing) {
      if (!mounted) return;
      setState(() {
        _isPlaying = playing;
      });
    });

    _speakingSub = tts.isSpeakingStream.listen((speaking) {
      if (!mounted) return;
      setState(() {
        _isSpeaking = speaking;
      });
    });
  }

  @override
  void dispose() {
    if (_isRecording) {
      unawaited(_recorder.stop());
    }
    if (_isPlaying) {
      unawaited(_player.stop());
    }
    if (_isSpeaking) {
      unawaited(_tts.stop());
    }
    _elapsedSub?.cancel();
    _amplitudeSub?.cancel();
    _autoStopSub?.cancel();
    _playingSub?.cancel();
    _speakingSub?.cancel();
    super.dispose();
  }

  Future<void> _toggleListen() async {
    final text = widget.exercise.text;
    if (text == null || text.trim().isEmpty) return;

    final tts = _tts;
    if (_isSpeaking) {
      await tts.stop();
      return;
    }

    if (_isPlaying) {
      await _player.stop();
    }

    setState(() {
      _hasListened = true;
      _errorMessage = null;
    });

    try {
      await tts.speak(text);
    } on TtsException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Yapay zekâ sesi çalınamadı. Lütfen tekrar dene.';
      });
    }
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      await _stopRecording();
    } else {
      await _startRecording();
    }
  }

  Future<void> _startRecording() async {
    if (!_canRecord || _isEvaluating) return;

    final permissionService = ref.read(microphonePermissionProvider);
    final status = await permissionService.requestPermission();
    if (!mounted) return;

    if (status != MicrophonePermissionState.granted) {
      setState(() {
        _permissionDenied = true;
        _permissionPermanentlyDenied =
            status == MicrophonePermissionState.permanentlyDenied;
      });
      return;
    }

    if (_isSpeaking) {
      await _tts.stop();
    }
    if (_isPlaying) {
      await _player.stop();
    }

    setState(() {
      _permissionDenied = false;
      _permissionPermanentlyDenied = false;
      _errorMessage = null;
      _recordedPath = null;
      _elapsedSeconds = 0;
      _amplitude = 0.0;
    });

    try {
      await _recorder.start();
      if (!mounted) return;
      setState(() {
        _isRecording = true;
      });
    } catch (error, stackTrace) {
      developer.log(
        'Recording failed to start',
        name: 'PracticeScreen',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _errorMessage =
            'Ses kaydı başlatılamadı. Lütfen tekrar dene.'
            '${kDebugMode ? ' ($error)' : ''}';
      });
    }
  }

  Future<void> _stopRecording() async {
    try {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _amplitude = 0.0;
        _recordedPath = path;
      });
    } catch (error, stackTrace) {
      developer.log(
        'Recording failed to stop',
        name: 'PracticeScreen',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _amplitude = 0.0;
        _errorMessage = 'Kayıt durdurulurken bir hata oluştu.';
      });
    }
  }

  Future<void> _togglePlayback() async {
    final path = _recordedPath;
    if (path == null || _isEvaluating) return;

    final player = _player;
    if (_isPlaying) {
      await player.stop();
      return;
    }

    if (_isSpeaking) {
      await _tts.stop();
    }

    try {
      await player.play(path);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Kayıt oynatılamadı. Lütfen tekrar dene.';
      });
    }
  }

  Future<void> _reRecord() async {
    if (_isPlaying) {
      await _player.stop();
    }
    setState(() {
      _recordedPath = null;
      _elapsedSeconds = 0;
      _amplitude = 0.0;
      _errorMessage = null;
    });
  }

  Future<void> _evaluate() async {
    final path = _recordedPath;
    if (path == null || _isEvaluating) return;

    final handOver = widget.onRecordingReady;
    if (handOver != null) {
      if (_isPlaying) await _player.stop();
      if (_isSpeaking) await _tts.stop();
      await handOver(path, _elapsedSeconds);
      return;
    }

    final user =
        ref.read(authStateProvider).value ??
        await ref.read(authStateProvider.future);
    if (!mounted) return;
    if (user == null) {
      setState(() {
        _errorMessage = 'Değerlendirme için oturum açmalısın.';
      });
      return;
    }

    if (_isPlaying) {
      await _player.stop();
    }
    if (_isSpeaking) {
      await _tts.stop();
    }

    setState(() {
      _isEvaluating = true;
      _errorMessage = null;
    });

    try {
      final bytes = await ref.read(readAudioBytesProvider)(path);
      // Scored on the phone: about a second, no AI request. The AI coach is
      // an optional extra on the feedback screen.
      final local = await ref.read(localScoreProvider)(bytes, widget.exercise);
      final EvaluationResult result;
      if (local != null) {
        if (local.overall == 0 && local.wpm == 0) {
          throw const AiException(SilentRecordingMessage.text);
        }
        result = local;
      } else {
        final userLevel =
            ref.read(currentUserProfileProvider).value?.level ?? 1;
        result = await ref
            .read(aiServiceProvider)
            .evaluate(
              uid: user.uid,
              audioBytes: bytes,
              exercise: widget.exercise,
              userLevel: userLevel,
              audioDurationSeconds: _elapsedSeconds,
            );
      }

      if (widget.onEvaluationComplete != null) {
        if (!mounted) return;
        setState(() {
          _isEvaluating = false;
        });
        await widget.onEvaluationComplete!(result);
        return;
      }

      // Persist session & update daily streak (non-fatal if offline blip happens after AI call).
      try {
        await ref.read(saveSessionProvider)(
          uid: user.uid,
          exerciseId: widget.exercise.id,
          lessonId: widget.lessonId,
          type: widget.exercise.type.name,
          result: result,
        );
      } catch (error, stackTrace) {
        developer.log(
          'Failed to save practice session for ${widget.exercise.id}',
          name: 'PracticeScreen',
          error: error,
          stackTrace: stackTrace,
        );
      }

      if (!mounted) return;
      setState(() {
        _isEvaluating = false;
      });

      final action = await context.push<String>(
        '/feedback',
        extra: FeedbackScreenArgs(
          title: widget.title,
          exercise: widget.exercise,
          lessonId: widget.lessonId,
          result: result,
          audioPath: path,
        ),
      );

      if (!mounted) return;
      if (action == 'retry') {
        await _reRecord();
      } else if (action == 'continue') {
        await Navigator.of(context).maybePop();
      }
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isEvaluating = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isEvaluating = false;
        _errorMessage = 'Değerlendirme alınamadı. İnternet bağlantını kontrol edip tekrar dene.';
      });
    }
  }

  Future<void> _retryPermission() async {
    final status = await ref
        .read(microphonePermissionProvider)
        .requestPermission();
    if (!mounted) return;
    setState(() {
      _permissionDenied = status != MicrophonePermissionState.granted;
      _permissionPermanentlyDenied =
          status == MicrophonePermissionState.permanentlyDenied;
    });
  }

  String _formatTime(int seconds) {
    final clamped = seconds < 0 ? 0 : seconds;
    final mins = clamped ~/ 60;
    final secs = clamped % 60;
    return '${mins.toString().padLeft(2, '0')}:'
        '${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    // Keep auth & profile streams active so evaluation has current uid/level ready.
    ref.watch(authStateProvider);
    ref.watch(currentUserProfileProvider);

    if (_permissionDenied) {
      final permView = _MicrophonePermissionView(
        permanentlyDenied: _permissionPermanentlyDenied,
        onOpenSettings: () =>
            ref.read(microphonePermissionProvider).openSettings(),
        onRetry: _retryPermission,
      );
      if (!widget.showAppBar) return permView;
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: permView,
      );
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final exercise = widget.exercise;
    final freeTarget = _freeTargetSeconds;
    final freeRemaining = freeTarget == null
        ? null
        : (freeTarget - _elapsedSeconds).clamp(0, freeTarget);

    final content = SafeArea(
      top: widget.showAppBar,
      child: _isEvaluating
          ? const _EvaluatingView()
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Chip(
                            avatar: Icon(
                              exerciseTypeIcon(exercise.type),
                              size: 18,
                            ),
                            label: Text(exercise.type.labelTr),
                          ),
                          if (exercise.durationSec != null)
                            Chip(label: Text('${exercise.durationSec} sn')),
                          if (exercise.targetWpm != null)
                            Chip(
                              label: Text(
                                'Hedef: ${exercise.targetWpm} kelime/dk',
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Yönerge',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        exercise.instruction,
                        style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                      ),
                      const SizedBox(height: 16),
                      if (exercise.type == ExerciseType.read)
                        _ReadableTextCard(text: exercise.text ?? ''),
                      if (exercise.type == ExerciseType.news)
                        TeleprompterCard(
                          text: exercise.text ?? '',
                          wordsPerMinute: exercise.targetWpm ?? 150,
                          running: _isRecording,
                          resetToken: _recordedPath == null && !_isRecording
                              ? 0
                              : 1,
                        ),
                      if (exercise.type == ExerciseType.free)
                        _FreeTopicCard(
                          topic: exercise.text ?? '',
                          remainingSeconds: freeRemaining ?? 30,
                          totalSeconds: freeTarget ?? 30,
                          isRecording: _isRecording,
                        ),
                      if (exercise.type == ExerciseType.repeat) ...[
                        _ReadableTextCard(text: exercise.text ?? ''),
                        const SizedBox(height: 12),
                        FilledButton.tonalIcon(
                          onPressed: _isRecording ? null : _toggleListen,
                          icon: Icon(
                            _isSpeaking ? Icons.stop : Icons.volume_up,
                          ),
                          label: Text(_isSpeaking ? 'Durdur' : 'Dinle'),
                        ),
                        if (!_hasListened) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Kayda başlamadan önce metni dinle.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.error_outline,
                                color: colorScheme.onErrorContainer,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onErrorContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Material(
                  elevation: 8,
                  color: colorScheme.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: _recordedPath == null
                        ? _RecordingControls(
                            isRecording: _isRecording,
                            canRecord: _canRecord,
                            amplitude: _amplitude,
                            elapsedText: _formatTime(_elapsedSeconds),
                            maxText: _formatTime(
                              RecorderService.maxDurationSeconds,
                            ),
                            onPressed: _toggleRecording,
                          )
                        : _PostRecordingControls(
                            durationText: _formatTime(_elapsedSeconds),
                            isPlaying: _isPlaying,
                            onTogglePlayback: _togglePlayback,
                            onReRecord: _reRecord,
                            onEvaluate: _evaluate,
                            evaluateLabel: widget.onRecordingReady == null
                                ? 'Değerlendir'
                                : 'Kaydı kullan, devam et',
                          ),
                  ),
                ),
              ],
            ),
    );

    if (!widget.showAppBar) return content;

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: content,
    );
  }
}

class _EvaluatingView extends StatelessWidget {
  const _EvaluatingView();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 56,
              height: 56,
              child: CircularProgressIndicator(strokeWidth: 4),
            ),
            const SizedBox(height: 24),
            Text(
              'Kaydın ölçülüyor…',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Hızın, durakların, tonlaman ve netliğin telefonda hesaplanıyor.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadableTextCard extends StatelessWidget {
  const _ReadableTextCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final paragraphs = text
        .split('\n')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList(growable: false);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < paragraphs.length; i++) ...[
              if (i > 0) const SizedBox(height: 14),
              Text(
                paragraphs[i],
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontSize: 20,
                  height: 1.65,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FreeTopicCard extends ConsumerWidget {
  const _FreeTopicCard({
    required this.topic,
    required this.remainingSeconds,
    required this.totalSeconds,
    required this.isRecording,
  });

  final String topic;
  final int remainingSeconds;
  final int totalSeconds;
  final bool isRecording;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // Count-up and countdown run together; tap to swap which one is big.
    final countUpBig = ref.watch(countUpPrimaryProvider);
    final elapsed = (totalSeconds - remainingSeconds).clamp(0, totalSeconds);
    final done = remainingSeconds == 0 && isRecording;
    final bigText = done
        ? 'Hedef süre doldu'
        : countUpBig
        ? 'Geçen süre: ${formatClock(elapsed)}'
        : 'Kalan süre: ${formatClock(remainingSeconds)}';
    final smallText = countUpBig
        ? 'Kalan ${formatClock(remainingSeconds)}'
        : 'Geçen ${formatClock(elapsed)}';
    const tabular = [FontFeature.tabularFigures()];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Konu',
              style: theme.textTheme.labelLarge?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              topic,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () =>
                  ref.read(countUpPrimaryProvider.notifier).set(!countUpBig),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: remainingSeconds == 0
                      ? colorScheme.secondaryContainer
                      : colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      countUpBig ? Icons.timer_outlined : Icons.hourglass_bottom,
                      size: 20,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        bigText,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: tabular,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      smallText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.outline,
                        fontFeatures: tabular,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.swap_vert, size: 14, color: colorScheme.outline),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordingControls extends StatelessWidget {
  const _RecordingControls({
    required this.isRecording,
    required this.canRecord,
    required this.amplitude,
    required this.elapsedText,
    required this.maxText,
    required this.onPressed,
  });

  final bool isRecording;
  final bool canRecord;
  final double amplitude;
  final String elapsedText;
  final String maxText;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final clampedAmp = amplitude.clamp(0.0, 1.0);

    final hint = isRecording
        ? 'Kaydediliyor... Durdurmak için dokun'
        : canRecord
        ? 'Kayda başlamak için mikrofona dokun'
        : 'Önce metni dinle';
    final ring = isRecording ? 80.0 + (clampedAmp * 24.0) : 80.0;
    return Row(
      children: [
        Expanded(
          child: Text(
            '$elapsedText / $maxText',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        SizedBox(
          width: 104,
          height: 104,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 100),
                width: ring,
                height: ring,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isRecording
                      ? colorScheme.error.withValues(
                          alpha: 0.18 + (clampedAmp * 0.22),
                        )
                      : colorScheme.primaryContainer.withValues(alpha: 0.45),
                ),
              ),
              SizedBox(
                width: 72,
                height: 72,
                child: ElevatedButton(
                  onPressed: canRecord ? onPressed : null,
                  style: ElevatedButton.styleFrom(
                    shape: const CircleBorder(),
                    padding: EdgeInsets.zero,
                    backgroundColor: isRecording
                        ? colorScheme.error
                        : colorScheme.primary,
                    foregroundColor: isRecording
                        ? colorScheme.onError
                        : colorScheme.onPrimary,
                  ),
                  child: Icon(
                    isRecording ? Icons.stop : Icons.mic,
                    size: 34,
                    semanticLabel: isRecording ? 'Kaydı durdur' : 'Kayda başla',
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Text(
            hint,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _PostRecordingControls extends StatelessWidget {
  const _PostRecordingControls({
    required this.durationText,
    required this.isPlaying,
    required this.onTogglePlayback,
    required this.onReRecord,
    required this.onEvaluate,
    this.evaluateLabel = 'Değerlendir',
  });

  final String evaluateLabel;
  final String durationText;
  final bool isPlaying;
  final VoidCallback onTogglePlayback;
  final VoidCallback onReRecord;
  final VoidCallback onEvaluate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline, color: colorScheme.primary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Kayıt hazır ($durationText)',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onTogglePlayback,
                icon: Icon(isPlaying ? Icons.stop : Icons.play_arrow),
                label: Text(isPlaying ? 'Durdur' : 'Kaydımı dinle'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onReRecord,
                icon: const Icon(Icons.replay),
                label: const Text('Tekrar kaydet'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: onEvaluate,
          icon: const Icon(Icons.auto_awesome),
          label: Text(evaluateLabel),
        ),
      ],
    );
  }
}

class _MicrophonePermissionView extends StatelessWidget {
  const _MicrophonePermissionView({
    required this.permanentlyDenied,
    required this.onOpenSettings,
    required this.onRetry,
  });

  final bool permanentlyDenied;
  final VoidCallback onOpenSettings;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: CircleAvatar(
                  radius: 36,
                  backgroundColor: colorScheme.errorContainer,
                  child: Icon(
                    Icons.mic_off,
                    size: 36,
                    color: colorScheme.onErrorContainer,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Mikrofon izni gerekli',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                permanentlyDenied
                    ? 'Sesini kaydedip diksiyonunu değerlendirebilmek için uygulama ayarlarından mikrofon iznini açmalısın. Kayıtların yalnızca cihazında saklanır.'
                    : 'Sesini kaydedip diksiyonunu değerlendirebilmek için mikrofon iznine ihtiyacımız var. Kayıtların yalnızca cihazında saklanır.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onOpenSettings,
                icon: const Icon(Icons.settings),
                label: const Text('Ayarları aç'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: onRetry,
                child: const Text('Tekrar dene'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dark teleprompter that scrolls at the target speed while recording.
class TeleprompterCard extends StatefulWidget {
  const TeleprompterCard({
    super.key,
    required this.text,
    required this.wordsPerMinute,
    required this.running,
    this.resetToken = 0,
  });

  final String text;
  final int wordsPerMinute;
  final bool running;

  /// Changes back to 0 when a new take starts, scrolling to the top.
  final int resetToken;

  @override
  State<TeleprompterCard> createState() => _TeleprompterCardState();
}

class _TeleprompterCardState extends State<TeleprompterCard> {
  final _controller = ScrollController();
  double _fontSize = 24;

  int get _wordCount =>
      widget.text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  @override
  void didUpdateWidget(covariant TeleprompterCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.running && !oldWidget.running) {
      _startScroll();
    } else if (!widget.running && oldWidget.running) {
      if (_controller.hasClients) {
        _controller.jumpTo(_controller.offset);
      }
    }
    if (widget.resetToken == 0 && oldWidget.resetToken != 0) {
      if (_controller.hasClients) _controller.jumpTo(0);
    }
  }

  void _startScroll() {
    if (!_controller.hasClients) return;
    _controller.jumpTo(0);
    final max = _controller.position.maxScrollExtent;
    if (max <= 0) return;
    final wpm = widget.wordsPerMinute.clamp(80, 220);
    final totalMs = (_wordCount / wpm * 60000).round();
    // Start after a short lead-in so the first line can be read.
    Future<void>.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted || !widget.running || !_controller.hasClients) return;
      _controller.animateTo(
        max,
        duration: Duration(
          milliseconds: (totalMs * 0.85).round().clamp(1000, 600000),
        ),
        curve: Curves.linear,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paragraphs = widget.text
        .split('\n')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 300,
          decoration: BoxDecoration(
            color: const Color(0xFF0B1A2E),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Stack(
            children: [
              ListView(
                controller: _controller,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 200),
                children: [
                  for (final p in paragraphs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Text(
                        p,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: _fontSize,
                          height: 1.55,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                ],
              ),
              // Reading line marker.
              Positioned(
                left: 0,
                right: 0,
                top: 70,
                child: IgnorePointer(
                  child: Container(height: 2, color: const Color(0x66F5C542)),
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            const Icon(Icons.format_size, size: 18),
            Expanded(
              child: Slider(
                value: _fontSize,
                min: 18,
                max: 34,
                divisions: 8,
                label: _fontSize.round().toString(),
                onChanged: (v) => setState(() => _fontSize = v),
              ),
            ),
            Text('${widget.wordsPerMinute} kelime/dk'),
          ],
        ),
      ],
    );
  }
}

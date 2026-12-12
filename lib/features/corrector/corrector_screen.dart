import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai/ai_service.dart';
import '../../core/audio/recorder_service.dart';
import '../../core/audio/tts_service.dart';
import '../../core/data/models/correction_result.dart';
import '../../core/data/models/curriculum.dart';
import '../auth/auth_service.dart';
import '../practice/practice_screen.dart' show readAudioBytesProvider;
import '../studio/studio_screen.dart' show CustomPracticeArgs;
import 'correction_history.dart';

/// Sample sentences the user can try with one tap.
const correctorExamples = [
  'herkez yalnış anladı bence yani',
  'Toplantıya katılımcıların hepsi geldiler ama sonuç olarak bir karar alınamadı.',
  'Ürünü geri iade etmek için müracat ettim, şey, cevap gelmedi.',
];

/// İfade Düzeltici (issue #10): corrects a typed or spoken sentence and
/// shows how a news anchor would say it.
class CorrectorScreen extends ConsumerStatefulWidget {
  const CorrectorScreen({super.key});

  static const int maxRecordSeconds = 60;
  static const int maxTextLength = 500;

  @override
  ConsumerState<CorrectorScreen> createState() => _CorrectorScreenState();
}

class _CorrectorScreenState extends ConsumerState<CorrectorScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  StreamSubscription<int>? _elapsedSub;
  StreamSubscription<String?>? _autoStopSub;
  StreamSubscription<bool>? _speakingSub;

  bool _isRecording = false;
  int _elapsed = 0;
  bool _loading = false;
  bool _speaking = false;
  String? _error;
  CorrectionResult? _result;

  late final RecorderService _recorder;
  late final TtsService _tts;

  @override
  void initState() {
    super.initState();
    _recorder = ref.read(recorderServiceProvider);
    _tts = ref.read(ttsServiceProvider);
    _speakingSub = _tts.isSpeakingStream.listen((v) {
      if (mounted) setState(() => _speaking = v);
    });
  }

  @override
  void dispose() {
    _elapsedSub?.cancel();
    _autoStopSub?.cancel();
    _speakingSub?.cancel();
    if (_recorder.isRecording) unawaited(_recorder.stop());
    unawaited(_tts.stop());
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String? get _uid => ref.read(authStateProvider).value?.uid;

  Future<void> _correctText() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Önce bir cümle yaz ya da mikrofona söyle.');
      return;
    }
    _focusNode.unfocus();
    await _run((service, uid) =>
        service.correctExpression(uid: uid, text: text));
  }

  Future<void> _run(
    Future<CorrectionResult> Function(CorrectionService s, String uid) call,
  ) async {
    final uid = _uid;
    if (uid == null || _loading) return;
    await _tts.stop();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await call(ref.read(correctionServiceProvider), uid);
      if (!mounted) return;
      setState(() {
        _result = result;
        if (result.spoken) _controller.text = result.original;
      });
      await ref.read(correctionHistoryProvider.notifier).add(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is AiException
            ? e.message
            : 'İfaden düzeltilemedi. Lütfen tekrar dene.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      await _stopAndSend();
      return;
    }
    final status =
        await ref.read(microphonePermissionProvider).requestPermission();
    if (!mounted) return;
    if (status != MicrophonePermissionState.granted) {
      final permanently = status == MicrophonePermissionState.permanentlyDenied;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Sesli giriş için mikrofon izni gerekiyor.'),
          action: permanently
              ? SnackBarAction(
                  label: 'Ayarlar',
                  onPressed: () =>
                      ref.read(microphonePermissionProvider).openSettings(),
                )
              : null,
        ),
      );
      return;
    }
    await _tts.stop();
    _focusNode.unfocus();
    try {
      await _recorder.start();
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Kayıt başlatılamadı. Lütfen tekrar dene.');
      return;
    }
    _elapsedSub?.cancel();
    _elapsedSub = _recorder.elapsedSecondsStream.listen((s) {
      if (!mounted) return;
      setState(() => _elapsed = s);
      if (s >= CorrectorScreen.maxRecordSeconds && _isRecording) {
        unawaited(_stopAndSend());
      }
    });
    _autoStopSub?.cancel();
    _autoStopSub = _recorder.autoStoppedPathStream.listen((path) {
      if (_isRecording) unawaited(_send(path));
    });
    setState(() {
      _isRecording = true;
      _elapsed = 0;
      _error = null;
    });
  }

  Future<void> _stopAndSend() async {
    if (!_isRecording) return;
    final path = await _recorder.stop();
    await _send(path);
  }

  Future<void> _send(String? path) async {
    _elapsedSub?.cancel();
    _autoStopSub?.cancel();
    if (!mounted) return;
    final seconds = _elapsed;
    setState(() => _isRecording = false);
    if (path == null) {
      setState(() => _error = 'Kayıt kaydedilemedi. Lütfen tekrar dene.');
      return;
    }
    if (seconds < 1) {
      setState(() => _error = 'Kayıt çok kısa. Cümleni söyleyip sonra durdur.');
      return;
    }
    final bytes = await ref.read(readAudioBytesProvider)(path);
    await _run((service, uid) => service.correctExpression(
          uid: uid,
          audioBytes: bytes,
          audioDurationSeconds: seconds,
        ));
  }

  Future<void> _listen(String text) async {
    if (_speaking) {
      await _tts.stop();
      return;
    }
    try {
      await _tts.speak(text);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is TtsException ? e.message : 'Yapay zekâ sesi çalınamadı.',
          ),
        ),
      );
    }
  }

  void _practice(CorrectionResult result) {
    unawaited(_tts.stop());
    final exercise = Exercise(
      id: 'ifade-${DateTime.now().millisecondsSinceEpoch}',
      type: ExerciseType.read,
      instruction:
          'Spiker gibi oku: anlam öbeklerinde dur, vurguyu ve tonlamayı '
          'haber diline uygun yap.',
      text: result.anchorVersion,
      focus: const ['telaffuz', 'vurgu', 'tonlama', 'durak'],
    );
    context.push(
      '/pratik',
      extra: CustomPracticeArgs(title: 'Şimdi sen oku', exercise: exercise),
    );
  }

  void _showFromHistory(CorrectionResult item) {
    unawaited(_tts.stop());
    setState(() {
      _result = item;
      _error = null;
      _controller.text = item.original;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final history = ref.watch(correctionHistoryProvider);
    final result = _result;
    final busy = _loading || _isRecording;

    return Scaffold(
      appBar: AppBar(title: const Text('İfade Düzeltici')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Text(
              'Bir cümle yaz ya da söyle. Dil bilgisi, yazım ve anlatım '
              'hatalarını düzeltelim, aynı cümleyi bir spikerin ağzından '
              'duyalım.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            _InputCard(
              controller: _controller,
              focusNode: _focusNode,
              isRecording: _isRecording,
              elapsed: _elapsed,
              loading: _loading,
              onRecord: _loading ? null : _toggleRecording,
              onCorrect: busy ? null : _correctText,
            ),
            if (result == null && !_loading) ...[
              const SizedBox(height: 12),
              Text('Örnek dene', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final ex in correctorExamples)
                    ActionChip(
                      label: Text(
                        ex,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: busy
                          ? null
                          : () {
                              _controller.text = ex;
                              _correctText();
                            },
                    ),
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              ),
            ],
            if (_loading) ...[
              const SizedBox(height: 32),
              const Center(child: CircularProgressIndicator()),
              const SizedBox(height: 12),
              const Center(child: Text('İfaden inceleniyor…')),
            ],
            if (result != null && !_loading) ...[
              const SizedBox(height: 16),
              CorrectionResultView(
                result: result,
                speaking: _speaking,
                onListen: () => _listen(result.anchorVersion),
                onPractice: () => _practice(result),
              ),
            ],
            if (history.isNotEmpty) ...[
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Geçmiş',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _confirmClear(context),
                    child: const Text('Temizle'),
                  ),
                ],
              ),
              for (var i = 0; i < history.length; i++)
                Dismissible(
                  key: ValueKey(
                    '${history[i].createdAt?.toIso8601String()}-$i-'
                    '${history[i].original.hashCode}',
                  ),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    color: theme.colorScheme.errorContainer,
                    child: const Icon(Icons.delete_outline),
                  ),
                  onDismissed: (_) => ref
                      .read(correctionHistoryProvider.notifier)
                      .removeAt(i),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      history[i].spoken ? Icons.mic_none : Icons.short_text,
                    ),
                    title: Text(
                      history[i].original,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      history[i].corrected,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _showFromHistory(history[i]),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Geçmiş silinsin mi?'),
        content: const Text('Bu cihazdaki tüm düzeltme geçmişin silinecek.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(correctionHistoryProvider.notifier).clear();
    }
  }
}

class _InputCard extends StatelessWidget {
  const _InputCard({
    required this.controller,
    required this.focusNode,
    required this.isRecording,
    required this.elapsed,
    required this.loading,
    required this.onRecord,
    required this.onCorrect,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isRecording;
  final int elapsed;
  final bool loading;
  final VoidCallback? onRecord;
  final VoidCallback? onCorrect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: controller,
              focusNode: focusNode,
              enabled: !isRecording && !loading,
              minLines: 2,
              maxLines: 5,
              maxLength: CorrectorScreen.maxTextLength,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onCorrect?.call(),
              decoration: InputDecoration(
                hintText: isRecording
                    ? 'Dinliyorum… Bitince durdur.'
                    : 'Bir cümle yaz veya söyle',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: isRecording ? 'Kaydı durdur' : 'Sesli söyle',
                  onPressed: onRecord,
                  style: isRecording
                      ? IconButton.styleFrom(
                          backgroundColor: theme.colorScheme.error,
                          foregroundColor: theme.colorScheme.onError,
                        )
                      : null,
                  icon: Icon(isRecording ? Icons.stop : Icons.mic),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isRecording
                        ? 'Kayıt: $elapsed / ${CorrectorScreen.maxRecordSeconds} sn'
                        : 'En fazla ${CorrectorScreen.maxRecordSeconds} sn',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isRecording
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: onCorrect,
                  icon: const Icon(Icons.auto_fix_high),
                  label: const Text('Düzelt'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows original vs corrected (diff highlighted), the list of changes,
/// the anchor version and the lesson note.
class CorrectionResultView extends StatelessWidget {
  const CorrectionResultView({
    super.key,
    required this.result,
    required this.speaking,
    required this.onListen,
    required this.onPractice,
  });

  final CorrectionResult result;
  final bool speaking;
  final VoidCallback onListen;
  final VoidCallback onPractice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const removedColor = Color(0xFFC62828);
    const addedColor = Color(0xFF2E7D32);
    final base = theme.textTheme.bodyLarge?.copyWith(height: 1.5);
    final diff = wordDiff(result.original, result.corrected);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      result.hasChanges
                          ? Icons.spellcheck
                          : Icons.check_circle_outline,
                      color: result.hasChanges ? scheme.primary : addedColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        result.hasChanges
                            ? 'Düzeltilmiş hali'
                            : 'Harika, ifaden doğru!',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text('Senin ifaden', style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    style: base,
                    children: [
                      for (final t in diff)
                        if (t.kind != DiffKind.added)
                          TextSpan(
                            text: '${t.text} ',
                            style: t.kind == DiffKind.removed
                                ? const TextStyle(
                                    color: removedColor,
                                    decoration: TextDecoration.lineThrough,
                                  )
                                : null,
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text('Doğrusu', style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    style: base,
                    children: [
                      for (final t in diff)
                        if (t.kind != DiffKind.removed)
                          TextSpan(
                            text: '${t.text} ',
                            style: t.kind == DiffKind.added
                                ? TextStyle(
                                    color: addedColor,
                                    fontWeight: FontWeight.w700,
                                    backgroundColor:
                                        addedColor.withValues(alpha: 0.10),
                                  )
                                : null,
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (result.changes.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Değişiklikler (${result.changes.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final c in result.changes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            children: [
                              Text(
                                c.from.isEmpty ? '(yok)' : c.from,
                                style: const TextStyle(
                                  color: removedColor,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                              const Icon(Icons.arrow_forward, size: 16),
                              Text(
                                c.to.isEmpty ? '(çıkarıldı)' : c.to,
                                style: const TextStyle(
                                  color: addedColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          if (c.reason.isNotEmpty)
                            Text(
                              c.reason,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF13315C), Color(0xFF0B2545)],
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.mic_external_on, color: Color(0xFFF5C542)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Spiker gibi söyle',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: const Color(0xFFF5C542),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: speaking ? 'Durdur' : 'Dinle',
                    onPressed: onListen,
                    color: Colors.white,
                    icon: Icon(speaking ? Icons.stop_circle : Icons.volume_up),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                result.anchorVersion,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: Colors.white,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFF5C542),
                  foregroundColor: const Color(0xFF0B2545),
                ),
                onPressed: onPractice,
                icon: const Icon(Icons.record_voice_over),
                label: const Text('Şimdi sen oku'),
              ),
            ],
          ),
        ),
        if (result.note.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            color: scheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lightbulb_outline,
                      color: scheme.onSecondaryContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      result.note,
                      style: TextStyle(color: scheme.onSecondaryContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

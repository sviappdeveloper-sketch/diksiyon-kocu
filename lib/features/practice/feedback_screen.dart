import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai/ai_service.dart';
import '../../core/audio/player_service.dart';
import '../../core/audio/tts_service.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/models/evaluation_result.dart';
import '../../core/data/user_repository.dart';
import '../auth/auth_service.dart';
import 'practice_screen.dart' show readAudioBytesProvider;

class FeedbackScreenArgs {
  const FeedbackScreenArgs({
    required this.title,
    required this.exercise,
    required this.result,
    required this.audioPath,
    this.lessonId,
  });

  final String title;
  final Exercise exercise;
  final EvaluationResult result;
  final String audioPath;
  final String? lessonId;
}

class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key, required this.args});

  final FeedbackScreenArgs args;

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  StreamSubscription<bool>? _playingSub;
  bool _isPlaying = false;
  late EvaluationResult _result = widget.args.result;
  bool _askingCoach = false;

  /// Optional AI listening for telaffuz and vurgu (uses the daily quota).
  Future<void> _askCoach() async {
    if (_askingCoach) return;
    final user = ref.read(authStateProvider).value;
    if (user == null) return;
    setState(() => _askingCoach = true);
    try {
      final bytes = await ref.read(readAudioBytesProvider)(
        widget.args.audioPath,
      );
      final ai = await ref
          .read(aiServiceProvider)
          .evaluate(
            uid: user.uid,
            audioBytes: bytes,
            exercise: widget.args.exercise,
            userLevel: ref.read(currentUserProfileProvider).value?.level ?? 1,
          );
      if (!mounted) return;
      setState(() => _result = ai);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is AiException
                ? e.message
                : 'Koç şu an dinleyemedi. Lütfen biraz sonra tekrar dene.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _askingCoach = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final player = ref.read(playerServiceProvider);
    _playingSub = player.isPlayingStream.listen((playing) {
      if (!mounted) return;
      setState(() {
        _isPlaying = playing;
      });
    });
  }

  @override
  void dispose() {
    _playingSub?.cancel();
    super.dispose();
  }

  Future<void> _togglePlayback() async {
    final player = ref.read(playerServiceProvider);
    if (_isPlaying) {
      await player.stop();
      return;
    }
    await ref.read(ttsServiceProvider).stop();
    try {
      await player.play(widget.args.audioPath);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kayıt oynatılamadı.')),
      );
    }
  }

  Future<void> _closeWith(String action) async {
    if (_isPlaying) {
      await ref.read(playerServiceProvider).stop();
    }
    await ref.read(ttsServiceProvider).stop();
    if (!mounted) return;
    Navigator.of(context).pop(action);
  }

  void _showIssueSheet(EvaluationIssue issue) {
    final tts = ref.read(ttsServiceProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final colorScheme = theme.colorScheme;

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        issue.word,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Chip(
                      label: Text(issue.type),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _IssueDetailRow(
                  label: 'Söylenen',
                  value: issue.said,
                  valueColor: colorScheme.error,
                ),
                const SizedBox(height: 10),
                _IssueDetailRow(
                  label: 'Doğrusu',
                  value: issue.correct,
                  valueColor: colorScheme.primary,
                ),
                const SizedBox(height: 10),
                _IssueDetailRow(
                  label: 'İpucu',
                  value: issue.tip,
                ),
                const SizedBox(height: 20),
                FilledButton.tonalIcon(
                  onPressed: () async {
                    if (_isPlaying) {
                      await ref.read(playerServiceProvider).stop();
                    }
                    try {
                      await tts.speak(issue.speakableCorrect);
                    } catch (e) {
                      if (!sheetContext.mounted) return;
                      ScaffoldMessenger.of(sheetContext).showSnackBar(
                        SnackBar(
                          content: Text(
                            e is TtsException
                                ? e.message
                                : 'Yapay zekâ sesi çalınamadı.',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.volume_up),
                  label: const Text('Doğru telaffuzu dinle'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final result = _result;
    final exercise = widget.args.exercise;

    return Scaffold(
      appBar: AppBar(title: Text('Değerlendirme • ${widget.args.title}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _OverallScoreSection(
              score: result.overall,
              wpm: result.wpm,
              targetWpm: exercise.targetWpm,
              summary: result.summary,
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ölçüt Puanları',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final entry in result.scores.labeledEntries) ...[
                      _MiniScoreBar(label: entry.label, value: entry.value),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (result.onDevice)
              _CoachCard(busy: _askingCoach, onAsk: _askCoach)
            else
              _TranscriptCard(
                transcript: result.transcript,
                issues: result.issues,
                onIssueTap: _showIssueSheet,
              ),
            if (result.strengths.isNotEmpty) ...[
              const SizedBox(height: 16),
              _BulletListCard(
                title: 'Güçlü Yönlerin',
                icon: Icons.check_circle_outline,
                iconColor: colorScheme.primary,
                items: result.strengths,
              ),
            ],
            if (result.nextSteps.isNotEmpty) ...[
              const SizedBox(height: 16),
              _BulletListCard(
                title: 'Sonraki Adımlar',
                icon: Icons.flag_outlined,
                iconColor: colorScheme.secondary,
                items: result.nextSteps,
              ),
            ],
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _togglePlayback,
              icon: Icon(_isPlaying ? Icons.stop : Icons.play_arrow),
              label: Text(_isPlaying ? 'Durdur' : 'Kaydımı dinle'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _closeWith('retry'),
                    icon: const Icon(Icons.replay),
                    label: const Text('Tekrar dene'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _closeWith('continue'),
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('Devam'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CoachCard extends StatelessWidget {
  const _CoachCard({required this.busy, required this.onAsk});

  final bool busy;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.phone_android, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Telefonda ölçüldü',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Hız, durak, tonlama, netlik ve akıcılık kaydının sesinden '
              'hesaplandı. Yanlış söylenen kelimeleri (telaffuz ve vurgu) '
              'bulmak için kaydını koça dinletebilirsin.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: busy ? null : onAsk,
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome),
              label: Text(
                busy ? 'Koç dinliyor…' : 'Koçtan telaffuz ve vurgu yorumu al',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverallScoreSection extends StatelessWidget {
  const _OverallScoreSection({
    required this.score,
    required this.wpm,
    required this.targetWpm,
    required this.summary,
  });

  final int score;
  final int wpm;
  final int? targetWpm;
  final String summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final progress = (score / 100.0).clamp(0.0, 1.0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            SizedBox(
              width: 144,
              height: 144,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 144,
                    height: 144,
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
                        '$score',
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                      Text(
                        '/ 100',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                Chip(
                  avatar: const Icon(Icons.speed, size: 18),
                  label: Text('$wpm kelime/dk'),
                ),
                if (targetWpm != null)
                  Chip(label: Text('Hedef: $targetWpm kelime/dk')),
              ],
            ),
            if (summary.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                summary,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniScoreBar extends StatelessWidget {
  const _MiniScoreBar({
    required this.label,
    required this.value,
  });

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(label, style: theme.textTheme.bodyMedium),
            ),
            Flexible(
              child: Text(
                '$value',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: (value / 100.0).clamp(0.0, 1.0),
            minHeight: 8,
            backgroundColor: colorScheme.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }
}

class _TranscriptCard extends StatelessWidget {
  const _TranscriptCard({
    required this.transcript,
    required this.issues,
    required this.onIssueTap,
  });

  final String transcript;
  final List<EvaluationIssue> issues;
  final void Function(EvaluationIssue issue) onIssueTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final matchedIssues = <EvaluationIssue>{};
    final spans = _buildHighlightedSpans(
      context,
      transcript: transcript,
      issues: issues,
      matchedIssues: matchedIssues,
    );
    final unmatchedIssues =
        issues.where((issue) => !matchedIssues.contains(issue)).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Konuşma Dökümü',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (issues.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Vurgulanan kelimelere dokunarak doğru söyleyişi ve ipucunu görebilirsin.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (transcript.trim().isEmpty)
              Text(
                'Konuşma algılanamadı.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            else
              Text.rich(
                TextSpan(
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.7),
                  children: spans,
                ),
              ),
            if (unmatchedIssues.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final issue in unmatchedIssues)
                    ActionChip(
                      label: Text(issue.word),
                      backgroundColor: colorScheme.errorContainer,
                      labelStyle: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                      side: BorderSide.none,
                      onPressed: () => onIssueTap(issue),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<InlineSpan> _buildHighlightedSpans(
    BuildContext context, {
    required String transcript,
    required List<EvaluationIssue> issues,
    required Set<EvaluationIssue> matchedIssues,
  }) {
    if (issues.isEmpty || transcript.isEmpty) {
      return [TextSpan(text: transcript)];
    }

    final colorScheme = Theme.of(context).colorScheme;
    final lowerTranscript = _turkishLower(transcript);

    // Find non-overlapping matches of issue words inside transcript.
    final matches = <({int start, int end, EvaluationIssue issue})>[];
    for (final issue in issues) {
      final needle = _turkishLower(issue.word.trim());
      if (needle.isEmpty) continue;
      final index = lowerTranscript.indexOf(needle);
      if (index < 0) continue;
      matches.add((start: index, end: index + needle.length, issue: issue));
    }

    matches.sort((a, b) => a.start.compareTo(b.start));

    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final match in matches) {
      if (match.start < cursor) continue;
      if (match.start > cursor) {
        spans.add(TextSpan(text: transcript.substring(cursor, match.start)));
      }
      final matchedText = transcript.substring(match.start, match.end);
      matchedIssues.add(match.issue);
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: GestureDetector(
            onTap: () => onIssueTap(match.issue),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                matchedText,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: colorScheme.onErrorContainer,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.underline,
                    ),
              ),
            ),
          ),
        ),
      );
      cursor = match.end;
    }

    if (cursor < transcript.length) {
      spans.add(TextSpan(text: transcript.substring(cursor)));
    }
    return spans;
  }

  String _turkishLower(String input) {
    return input
        .replaceAll('İ', 'i')
        .replaceAll('I', 'ı')
        .toLowerCase();
  }
}

class _BulletListCard extends StatelessWidget {
  const _BulletListCard({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.items,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: iconColor),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('• '),
                  Expanded(
                    child: Text(
                      items[i],
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _IssueDetailRow extends StatelessWidget {
  const _IssueDetailRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: valueColor,
            fontWeight: valueColor != null ? FontWeight.w600 : null,
          ),
        ),
      ],
    );
  }
}

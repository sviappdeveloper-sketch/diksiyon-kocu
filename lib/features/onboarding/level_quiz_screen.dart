import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/fixed_action_layout.dart';
import '../../core/audio/listening_audio.dart';
import '../../core/data/curriculum_repository.dart';
import '../../core/data/level_calculator.dart';
import '../auth/auth_service.dart';
import 'level_quiz.dart';
import 'onboarding_providers.dart';

/// Seviye Belirleme: 10 multiple-choice questions + 3 one-time listenings.
class LevelQuizScreen extends ConsumerStatefulWidget {
  const LevelQuizScreen({super.key});

  @override
  ConsumerState<LevelQuizScreen> createState() => _LevelQuizScreenState();
}

enum _ClipState { notPlayed, playing, played, failed }

class _LevelQuizScreenState extends ConsumerState<LevelQuizScreen> {
  static const _questions = LevelQuiz.questions;

  bool _started = false;
  int _index = 0;
  final Set<int> _selected = {};
  final Map<String, List<int>> _answers = {};
  final Map<String, _ClipState> _clips = {};
  LevelQuizResult? _result;
  bool _saving = false;

  late final ListeningAudio _audio;

  QuizQuestion get _question => _questions[_index];

  @override
  void initState() {
    super.initState();
    _audio = ref.read(listeningAudioProvider);
    // Generate the listening clips while the user answers the questions.
    _audio.prefetch([
      for (final q in _questions)
        if (q.kind == QuizKind.listening)
          (asset: q.audioAsset, text: q.audioText ?? ''),
    ]);
  }

  @override
  void dispose() {
    // Leaving the screen stops any clip; it still counts as listened.
    _audio.stop();
    super.dispose();
  }

  Future<void> _playClip() async {
    final q = _question;
    final state = _clips[q.id] ?? _ClipState.notPlayed;
    if (state == _ClipState.playing || state == _ClipState.played) return;
    setState(() => _clips[q.id] = _ClipState.playing);
    try {
      await _audio.play((asset: q.audioAsset, text: q.audioText ?? ''));
      if (!mounted) return;
      setState(() => _clips[q.id] = _ClipState.played);
    } catch (error, stackTrace) {
      developer.log(
        'Listening clip failed',
        name: 'LevelQuizScreen',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted) return;
      // Nothing was heard: the user may try again.
      setState(() => _clips[q.id] = _ClipState.failed);
    }
  }

  void _skipClip() {
    setState(() => _clips[_question.id] = _ClipState.played);
  }

  void _toggle(int i) {
    setState(() {
      if (_question.multi) {
        if (!_selected.remove(i)) _selected.add(i);
      } else {
        _selected
          ..clear()
          ..add(i);
      }
    });
  }

  void _goTo(int index) {
    _selected
      ..clear()
      ..addAll(_answers[_questions[index].id] ?? const []);
    _index = index;
  }

  void _back() {
    if (_index == 0) return;
    if (_selected.isNotEmpty) {
      _answers[_question.id] = (_selected.toList()..sort());
    }
    setState(() => _goTo(_index - 1));
  }

  Future<void> _next() async {
    if (_selected.isEmpty) return;
    _answers[_question.id] = (_selected.toList()..sort());
    if (_index + 1 < _questions.length) {
      setState(() => _goTo(_index + 1));
      return;
    }
    final result = LevelQuiz.score(_answers);
    setState(() {
      _result = result;
      _saving = true;
    });
    ref.read(levelQuizResultProvider.notifier).set(result);
    final user = ref.read(authStateProvider).value;
    if (user != null) {
      try {
        await ref.read(saveLevelQuizProvider)(user.uid, result);
      } catch (error, stackTrace) {
        developer.log(
          'Failed to save level quiz',
          name: 'LevelQuizScreen',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) {
      return _QuizIntro(onStart: () => setState(() => _started = true));
    }
    final result = _result;
    if (result != null) {
      return _QuizResultView(result: result, saving: _saving);
    }

    final theme = Theme.of(context);
    final q = _question;
    final total = _questions.length;
    final isListening = q.kind == QuizKind.listening;
    final clip = _clips[q.id] ?? _ClipState.notPlayed;
    final optionsVisible = !isListening || clip == _ClipState.played;
    final section = switch (q.kind) {
      QuizKind.profile => 'Seni tanıyalım',
      QuizKind.knowledge => 'Bilgi sorusu',
      QuizKind.listening => 'Dinleme',
    };

    return Scaffold(
      appBar: AppBar(
        title: Text('Seviye Belirleme (${_index + 1}/$total)'),
        automaticallyImplyLeading: context.canPop(),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(value: (_index + 1) / total),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                children: [
                  Text(
                    section,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    q.prompt,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (q.multi) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Birden fazla seçebilirsin.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                  if (q.hint != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      q.hint!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (isListening)
                    _ClipCard(
                      state: clip,
                      onPlay: _playClip,
                      onSkip: _skipClip,
                    ),
                  if (optionsVisible)
                    for (var i = 0; i < q.options.length; i++)
                      _OptionTile(
                        text: q.options[i].text,
                        selected: _selected.contains(i),
                        multi: q.multi,
                        onTap: () => _toggle(i),
                      ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Row(
                children: [
                  if (_index > 0) ...[
                    OutlinedButton.icon(
                      onPressed: _back,
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Geri'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 52),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: _selected.isEmpty ? null : _next,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      child: Text(_index + 1 == total ? 'Sonucu gör' : 'İleri'),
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

class _QuizIntro extends StatelessWidget {
  const _QuizIntro({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Seviye Belirleme'),
        automaticallyImplyLeading: context.canPop(),
      ),
      body: FixedActionLayout(
        action: FilledButton.icon(
          onPressed: onStart,
          icon: const Icon(Icons.play_arrow),
          label: const Text('Teste başla'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        ),
        children: [
          Text(
            'Önce seni tanıyalım',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Hedefin, eksiklerin ve güçlü yanların için 10 kısa soru, '
            'ardından kulağını ölçen 3 dinleme sorusu var. Sonunda '
            'seviyeni gösterip sesli analize geçeceğiz.',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.checklist_rtl),
            title: Text('10 kısa soru'),
          ),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.headphones),
            title: Text('3 dinleme sorusu'),
            subtitle: Text(
              'Her kayıt yalnızca bir kez dinlenebilir. Kulaklık takman '
              've sesi açman önerilir.',
            ),
          ),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.timer_outlined),
            title: Text('Yaklaşık 3 dakika'),
          ),
        ],
      ),
    );
  }
}

class _ClipCard extends StatelessWidget {
  const _ClipCard({
    required this.state,
    required this.onPlay,
    required this.onSkip,
  });

  final _ClipState state;
  final VoidCallback onPlay;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, label) = switch (state) {
      _ClipState.notPlayed => (
        Icons.play_circle_fill,
        'Dinle (yalnızca 1 kez)',
      ),
      _ClipState.playing => (Icons.graphic_eq, 'Dinleniyor…'),
      _ClipState.played => (Icons.check_circle, 'Dinlendi'),
      _ClipState.failed => (Icons.refresh, 'Ses çalınamadı, tekrar dene'),
    };
    final canPlay = state == _ClipState.notPlayed || state == _ClipState.failed;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            FilledButton.icon(
              onPressed: canPlay ? onPlay : null,
              icon: Icon(icon),
              label: Text(label),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            ),
            if (state == _ClipState.playing) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (state == _ClipState.failed) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onSkip,
                child: const Text('Dinlemeden cevapla'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.text,
    required this.selected,
    required this.onTap,
    this.multi = false,
  });

  final String text;
  final bool selected;
  final bool multi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected ? scheme.secondaryContainer : scheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Icon(
                  multi
                      ? (selected
                            ? Icons.check_box
                            : Icons.check_box_outline_blank)
                      : (selected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked),
                  color: selected ? scheme.primary : scheme.outline,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(text)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuizResultView extends ConsumerWidget {
  const _QuizResultView({required this.result, required this.saving});

  final LevelQuizResult result;
  final bool saving;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final curriculum = ref.watch(curriculumProvider).value;
    final level = curriculum?.levels
        .where((l) => l.id == result.level)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Seviyen'),
        automaticallyImplyLeading: false,
      ),
      body: FixedActionLayout(
        action: FilledButton.icon(
          onPressed: saving
              ? null
              : () => context.canPop()
                  ? context.pushReplacement('/placement')
                  : context.go('/placement'),
          icon: const Icon(Icons.mic),
          label: const Text('Sesli analize geç'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        ),
        children: [
          Center(
            child: CircleAvatar(
              radius: 44,
              backgroundColor: theme.colorScheme.primary,
              child: Text(
                '${result.level}',
                style: theme.textTheme.displaySmall?.copyWith(
                  color: theme.colorScheme.onPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            level?.name ?? 'Seviye ${result.level}',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (level != null) ...[
            const SizedBox(height: 6),
            Text(
              level.description,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
          ],
          const SizedBox(height: 20),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.quiz_outlined),
                  title: const Text('Bilgi soruları'),
                  trailing: Text('${result.knowledgeCorrect}/5'),
                ),
                ListTile(
                  leading: const Icon(Icons.headphones),
                  title: const Text('Dinleme'),
                  trailing: Text('${result.listeningCorrect}/3'),
                ),
                if (result.weaknesses.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: const Text('Odaklanacağımız alanlar'),
                    subtitle: Text(
                      result.weaknesses
                          .map(LevelCalculator.labelForScoreKey)
                          .join(', '),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Şimdi 3 kısa metni sesli okuyacaksın. Yapay zekâ kaydını '
            'dinleyip seviyeni kesinleştirecek ve sana özel programı '
            'hazırlayacak.',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai/ai_service.dart';
import '../../core/audio/tts_service.dart';
import '../../core/data/curriculum_repository.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/models/news_script.dart';
import '../../core/data/user_repository.dart';
import '../auth/auth_service.dart';
import '../auth/profile_avatar_button.dart';

/// Arguments for the free-form practice route `/pratik`.
class CustomPracticeArgs {
  const CustomPracticeArgs({required this.title, required this.exercise});

  final String title;
  final Exercise exercise;
}

const _categories = [
  'Gündem',
  'Ekonomi',
  'Bilim-Teknoloji',
  'Spor',
  'Kültür-Sanat',
  'Hava Durumu',
  'Sağlık',
];

/// Stüdyo: AI news scripts + teleprompter practice (issue #9).
class StudioScreen extends ConsumerStatefulWidget {
  const StudioScreen({super.key});

  @override
  ConsumerState<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends ConsumerState<StudioScreen> {
  String _category = _categories.first;
  String _length = 'medium';
  bool _loading = false;
  String? _error;
  NewsScript? _script;

  Future<void> _generate() async {
    final user = ref.read(authStateProvider).value;
    if (user == null || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final level = ref.read(currentUserProfileProvider).value?.level ?? 1;
      final script = await ref.read(newsServiceProvider).newsScript(
            uid: user.uid,
            category: _category,
            length: _length,
            level: level,
            focus: ref
                .read(currentUserProfileProvider)
                .value
                ?.weaknesses
                .join(', '),
          );
      if (!mounted) return;
      setState(() => _script = script);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is AiException
            ? e.message
            : 'Haber metni hazırlanamadı. Lütfen tekrar dene.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openTeleprompter(NewsScript script) {
    final exercise = Exercise(
      id: 'studio-${DateTime.now().millisecondsSinceEpoch}',
      type: ExerciseType.news,
      instruction:
          'Kayda bastığında metin akmaya başlar. Kameraya anlatır gibi, '
          'sarı çizginin hizasındaki satırı oku.',
      text: script.fullText,
      focus: const ['tonlama', 'durak', 'hiz', 'vurgu'],
      targetWpm: 150,
    );
    context.push(
      '/pratik',
      extra: CustomPracticeArgs(title: script.title, exercise: exercise),
    );
  }

  Future<void> _listen(String text) async {
    try {
      await ref.read(ttsServiceProvider).speak(text);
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final curriculum = ref.watch(curriculumProvider).value;
    final readyNews = <(Exercise, String)>[
      if (curriculum != null)
        for (final m in curriculum.modules)
          for (final l in m.lessons)
            for (final e in l.exercises)
              if (e.type == ExerciseType.news) (e, l.title),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stüdyo'),
        actions: [
          IconButton(
            tooltip: 'İfade Düzeltici',
            onPressed: () => context.push('/ifade'),
            icon: const Icon(Icons.edit_note),
          ),
          const ProfileAvatarButton(),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF13315C), Color(0xFF0B2545)],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.live_tv, color: Color(0xFFF5C542)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Haber stüdyosu',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Yapay zekâ sana kurgusal bir haber yazsın; teleprompter '
                  'akarken spiker gibi oku, sonra puanını al.',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kategori',
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in _categories)
                        ChoiceChip(
                          label: Text(c),
                          selected: _category == c,
                          onSelected: (_) => setState(() => _category = c),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text('Uzunluk', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'short', label: Text('Kısa')),
                      ButtonSegment(value: 'medium', label: Text('Orta')),
                      ButtonSegment(value: 'long', label: Text('Uzun')),
                    ],
                    selected: {_length},
                    onSelectionChanged: (s) =>
                        setState(() => _length = s.first),
                  ),
                  const SizedBox(height: 14),
                  if (_error != null) ...[
                    Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    const SizedBox(height: 8),
                  ],
                  FilledButton.icon(
                    onPressed: _loading ? null : _generate,
                    icon: _loading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome),
                    label: Text(
                      _loading ? 'Haber yazılıyor…' : 'Haber metni üret',
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_script != null) ...[
            const SizedBox(height: 16),
            _ScriptPreview(
              script: _script!,
              onTeleprompter: () => _openTeleprompter(_script!),
              onListen: _listen,
            ),
          ],
          if (readyNews.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Hazır haber metinleri',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            for (final (e, lessonTitle) in readyNews)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.article_outlined),
                    title: Text(
                      (e.text ?? '').split('\n').first,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(lessonTitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/exercise/${e.id}'),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ScriptPreview extends StatelessWidget {
  const _ScriptPreview({
    required this.script,
    required this.onTeleprompter,
    required this.onListen,
  });

  final NewsScript script;
  final VoidCallback onTeleprompter;
  final Future<void> Function(String text) onListen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              script.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${script.category} · ${script.wordCount} kelime · '
              '~${script.estimatedSeconds} sn',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Text(
              script.spot,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            for (final p in script.body)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(p, style: theme.textTheme.bodyMedium),
              ),
            if (script.pronunciationNotes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Okunuş notları',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              for (final n in script.pronunciationNotes)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(n.word),
                  subtitle: Text(n.note),
                  trailing: IconButton(
                    icon: const Icon(Icons.volume_up),
                    tooltip: 'Dinle',
                    onPressed: () => onListen(n.word),
                  ),
                ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => onListen(script.fullText),
                    icon: const Icon(Icons.headphones),
                    label: const Text('Spikerden dinle'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onTeleprompter,
                    icon: const Icon(Icons.videocam),
                    label: const Text('Teleprompter'),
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

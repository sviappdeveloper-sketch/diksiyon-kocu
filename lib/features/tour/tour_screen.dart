import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/curriculum_repository.dart';
import '../../core/data/models/curriculum.dart';
import '../lessons/lesson_icons.dart';

/// "Gezinmek istiyorum": guest tour of the program's levels with small
/// examples. No account is needed (App Store 5.1.1).
class TourScreen extends ConsumerStatefulWidget {
  const TourScreen({super.key});

  @override
  ConsumerState<TourScreen> createState() => _TourScreenState();
}

class _TourScreenState extends ConsumerState<TourScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/menu');
    }
  }

  @override
  Widget build(BuildContext context) {
    final curriculumAsync = ref.watch(curriculumProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Programı tanı'),
        leading: IconButton(
          tooltip: 'Ana menü',
          icon: const Icon(Icons.close),
          onPressed: _close,
        ),
      ),
      body: curriculumAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: FilledButton(
            onPressed: () => ref.invalidate(curriculumProvider),
            child: const Text('Tekrar dene'),
          ),
        ),
        data: (curriculum) {
          final pages = <Widget>[
            const _HowItWorksPage(),
            for (final level in curriculum.levels)
              _LevelPage(level: level, curriculum: curriculum),
            const _ToolsPage(),
            _JoinPage(onJoin: _close),
          ];
          final last = pages.length - 1;
          return SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: PageView(
                    controller: _controller,
                    onPageChanged: (i) => setState(() => _page = i),
                    children: pages,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  child: Row(
                    children: [
                      Text('${_page + 1}/${pages.length}'),
                      const Spacer(),
                      if (_page > 0)
                        TextButton(
                          onPressed: () => _controller.previousPage(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                          ),
                          child: const Text('Geri'),
                        ),
                      const SizedBox(width: 8),
                      if (_page < last)
                        FilledButton(
                          onPressed: () => _controller.nextPage(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                          ),
                          child: const Text('İleri'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PageFrame extends StatelessWidget {
  const _PageFrame({
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String eyebrow;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Icon(icon, color: theme.colorScheme.onPrimaryContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                eyebrow,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        ...children,
      ],
    );
  }
}

class _HowItWorksPage extends StatelessWidget {
  const _HowItWorksPage();

  @override
  Widget build(BuildContext context) {
    return const _PageFrame(
      icon: Icons.route_outlined,
      eyebrow: 'Diksiyon Koçu nasıl çalışır?',
      title: 'Seviyeni ölç, eksiğine göre çalış',
      children: [
        _Step(
          n: 1,
          title: 'Seviye Belirleme',
          text:
              '10 kısa soru ve 3 dinleme sorusuyla hedefini, '
              'eksiklerini ve kulağını ölçeriz.',
        ),
        _Step(
          n: 2,
          title: 'Sesli Diksiyon Analizi',
          text:
              '3 kısa metin okursun; yapay zekâ telaffuz, vurgu, tonlama, '
              'durak, hız, netlik ve akıcılığını puanlar.',
        ),
        _Step(
          n: 3,
          title: 'Kişisel 4 haftalık program',
          text:
              'Rapordaki kusurlarına göre her gün yapacağın alıştırmalar '
              'hazırlanır.',
        ),
        _Step(
          n: 4,
          title: '5 kademede ilerleme',
          text:
              'Başlangıç → Gelişen → Orta → İleri → Spiker. Puanların '
              'yükseldikçe kademen otomatik artar.',
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.title, required this.text});

  final int n;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: theme.colorScheme.primary,
            child: Text(
              '$n',
              style: TextStyle(
                color: theme.colorScheme.onPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(text, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LevelPage extends StatelessWidget {
  const _LevelPage({required this.level, required this.curriculum});

  final Level level;
  final Curriculum curriculum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    var modules = curriculum.modules
        .where((m) => m.minLevel == level.id)
        .toList();
    final isTop = modules.isEmpty;
    if (isTop) {
      // The top level polishes the most demanding modules.
      modules = curriculum.modules
          .where((m) => m.minLevel >= level.id - 2)
          .toList()
          .reversed
          .take(2)
          .toList();
    }
    Exercise? example;
    for (final m in modules) {
      for (final lesson in m.lessons) {
        for (final e in lesson.exercises) {
          if (example == null && (e.text?.trim().isNotEmpty ?? false)) {
            example = e;
          }
        }
      }
    }

    return _PageFrame(
      icon: Icons.stairs_outlined,
      eyebrow: '${level.id}. kademe',
      title: level.name,
      children: [
        Text(level.description, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 16),
        Text(
          isTop
              ? 'Bu kademede ustalaştığın modüller'
              : 'Bu kademede açılan modüller',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        for (final m in modules)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(moduleIconFromName(m.icon)),
            title: Text(m.title),
            subtitle: Text(m.summary),
          ),
        if (example != null) ...[
          const SizedBox(height: 8),
          Card(
            color: theme.colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.lightbulb_outline,
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Küçük bir örnek',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    example.instruction,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '“${example.text!.trim()}”',
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontStyle: FontStyle.italic,
                      color: theme.colorScheme.onSecondaryContainer,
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

class _ToolsPage extends StatelessWidget {
  const _ToolsPage();

  @override
  Widget build(BuildContext context) {
    return const _PageFrame(
      icon: Icons.apps_outlined,
      eyebrow: 'Uygulamada neler var?',
      title: 'Her gün birkaç dakika',
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.today),
          title: Text('Bugün'),
          subtitle: Text(
            'Programındaki günlük alıştırmalar ve haftanın hedefi.',
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.school),
          title: Text('Dersler'),
          subtitle: Text(
            '11 modül: nefesten canlı yayına kadar teori ve pratik.',
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.videocam),
          title: Text('Stüdyo'),
          subtitle: Text('Haber metni üret, akan teleprompter ile sunum yap.'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.insights),
          title: Text('İlerleme'),
          subtitle: Text('Puanların, serin ve kademen hesabında saklanır.'),
        ),
      ],
    );
  }
}

class _JoinPage extends StatelessWidget {
  const _JoinPage({required this.onJoin});

  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    return _PageFrame(
      icon: Icons.verified_outlined,
      eyebrow: 'Hazır mısın?',
      title: 'Seviyeni ölçmek için üye ol',
      children: [
        Text(
          'Üyelikle seviye testin, kayıtlarının puanları ve ders programın '
          'hesabına kaydedilir; telefon değiştirsen de kaldığın yerden '
          'devam edersin. Hesabını istediğin zaman uygulamadan silebilirsin.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: onJoin,
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Üye ol ve başla'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
      ],
    );
  }
}

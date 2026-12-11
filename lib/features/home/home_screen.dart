import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/curriculum_repository.dart';
import '../../core/data/models/diagnosis_report.dart';
import '../../core/data/models/user_profile.dart';
import '../../core/data/user_repository.dart';
import '../auth/auth_service.dart';
import '../auth/profile_avatar_button.dart';
import '../onboarding/report_screen.dart' show severityColor;
import 'program_section.dart';

/// "Bugün" = main menu (ARCHITECTURE §5c).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentUserProfileProvider).value;
    final user = ref.watch(authStateProvider).value;
    final firstName = (user?.displayName ?? '').trim().split(' ').first;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bugün'),
        actions: const [ProfileAvatarButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          _Header(firstName: firstName, profile: profile),
          const SizedBox(height: 16),
          _AnalysisCard(profile: profile),
          const SizedBox(height: 16),
          const ProgramSection(),
          const SizedBox(height: 16),
          const _QuickActions(),
        ],
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.firstName, required this.profile});

  final String firstName;
  final UserProfile? profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final levels = ref.watch(curriculumProvider).value?.levels;
    final level = profile?.level ?? 1;
    final levelName =
        levels?.where((l) => l.id == level).firstOrNull?.name ?? 'Seviye $level';
    final nextMin = levels?.where((l) => l.id == level + 1).firstOrNull?.minScore;
    final curMin = levels?.where((l) => l.id == level).firstOrNull?.minScore ?? 0;
    final score = profile?.levelScore ?? 0;
    final progress = nextMin == null
        ? 1.0
        : ((score - curMin) / (nextMin - curMin)).clamp(0.0, 1.0);

    return Container(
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
              Expanded(
                child: Text(
                  firstName.isEmpty ? 'Merhaba!' : 'Merhaba $firstName!',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '🔥 ${profile?.streak ?? 0} gün',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.workspace_premium, color: Color(0xFFF5C542)),
              const SizedBox(width: 6),
              Text(
                profile?.placementDone == true
                    ? 'Seviye: $levelName'
                    : 'Seviyen henüz ölçülmedi',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: const Color(0xFFF5C542),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if (profile?.placementDone == true) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                color: const Color(0xFFF5C542),
                backgroundColor: Colors.white24,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              nextMin == null
                  ? 'En üst seviyedesin.'
                  : 'Sonraki seviyeye ${(nextMin - score).clamp(0, 100).round()} puan',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
            ),
          ],
        ],
      ),
    );
  }
}

class _AnalysisCard extends ConsumerWidget {
  const _AnalysisCard({required this.profile});

  final UserProfile? profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final reportId = profile?.lastReportId;
    final saved =
        reportId == null ? null : ref.watch(reportProvider(reportId)).value;

    if (saved == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.graphic_eq, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Diksiyon Analizi',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Seviyeni ölç: 3 metin, yaklaşık 3 dakika. Kusurlarını ve '
                'eksiklerini gösteren raporunu al.',
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => context.push('/placement'),
                icon: const Icon(Icons.mic),
                label: const Text('Analize başla'),
              ),
            ],
          ),
        ),
      );
    }

    final topDefects = saved.report?.defects.take(2).toList() ?? const <Defect>[];
    final date = saved.createdAt;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.fact_check_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Son Diksiyon Analizin',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${saved.average.round()}/100',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            if (date != null)
              Text(
                '${date.day}.${date.month}.${date.year}',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 8),
            for (final d in topDefects)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Icon(Icons.circle, size: 10, color: severityColor(d.severity)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(d.title)),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: () => context.push('/rapor/${saved.id}'),
                    child: const Text('Raporu gör'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => context.push('/placement'),
                    child: const Text('Yeniden ölç'),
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

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final items = <({IconData icon, String label, VoidCallback onTap})>[
      (icon: Icons.school, label: 'Dersler', onTap: () => context.go('/dersler')),
      (icon: Icons.videocam, label: 'Stüdyo', onTap: () => context.go('/studyo')),
      (
        icon: Icons.edit_note,
        label: 'İfade Düzeltici',
        onTap: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('İfade Düzeltici yakında geliyor.')),
            ),
      ),
      (icon: Icons.insights, label: 'İlerleme', onTap: () => context.go('/ilerleme')),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 2.2,
      children: [
        for (final item in items)
          Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: item.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Icon(item.icon, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item.label,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

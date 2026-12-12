import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/curriculum_repository.dart';
import '../../core/data/models/user_profile.dart';
import '../../core/data/user_repository.dart';
import '../auth/auth_service.dart';
import '../auth/profile_avatar_button.dart';
import '../profile/analysis_card.dart';
import '../profile/notification_settings_tile.dart';
import 'program_section.dart';

/// "Bugün" = main menu (ARCHITECTURE §5c).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentUserProfileProvider).value;
    final user = ref.watch(authStateProvider).value;
    final firstName = (user?.displayName ?? '').trim().split(' ').first;
    final hasPlan = ref.watch(planProvider).value != null;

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
          // Before the program exists the analysis is the next step; after
          // that it lives on the profile page.
          if (!hasPlan) ...[
            DiagnosisAnalysisCard(profile: profile),
            const SizedBox(height: 16),
          ],
          const NotificationOptInCard(),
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
        onTap: () => context.push('/ifade'),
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

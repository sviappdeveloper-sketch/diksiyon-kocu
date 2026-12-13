import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/curriculum_repository.dart';
import '../../core/data/user_repository.dart';
import '../auth/auth_service.dart';
import '../auth/profile_avatar_button.dart';
import 'analysis_card.dart';
import 'notification_settings_tile.dart';

/// Profile: who you are, your last analysis, settings and account.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;
    final profile = ref.watch(currentUserProfileProvider).value;
    final levels = ref.watch(curriculumProvider).value?.levels;
    final theme = Theme.of(context);
    final displayName = (user?.displayName?.trim().isNotEmpty ?? false)
        ? user!.displayName!
        : 'Kullanıcı';
    final email = user?.email;
    final level = profile?.level ?? 1;
    final levelName =
        levels?.where((l) => l.id == level).firstOrNull?.name ??
        'Seviye $level';

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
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
              children: [
                Row(
                  children: [
                    UserAvatar(user: user, radius: 30),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (email != null && email.isNotEmpty)
                            Text(
                              email,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white70,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _StatPill(
                      icon: Icons.workspace_premium,
                      value: levelName,
                      label: 'Seviye',
                    ),
                    const SizedBox(width: 8),
                    _StatPill(
                      icon: Icons.local_fire_department,
                      value: '${profile?.streak ?? 0} gün',
                      label: 'Seri',
                    ),
                    const SizedBox(width: 8),
                    _StatPill(
                      icon: Icons.task_alt,
                      value: '${profile?.completedLessons.length ?? 0}',
                      label: 'Ders',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          DiagnosisAnalysisCard(profile: profile),
          const SizedBox(height: 20),
          const _SectionTitle('Ayarlar'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CoachVoicePicker(),
                  const Divider(height: 28),
                  _DailyGoalPicker(current: profile?.minutesPerDay ?? 15),
                  const Divider(height: 28),
                  const NotificationSettingsSection(),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const _SectionTitle('Hesap'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('Gizlilik Politikası'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/yasal/gizlilik'),
                ),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Kullanım Koşulları'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/yasal/kosullar'),
                ),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Çıkış yap'),
                  onTap: () => ref.read(authServiceProvider).signOut(),
                ),
                ListTile(
                  leading: Icon(
                    Icons.delete_forever_outlined,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    'Hesabı sil',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  onTap: () => confirmAndDeleteAccount(context, ref),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white12,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Icon(icon, color: const Color(0xFFF5C542), size: 20),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyGoalPicker extends ConsumerWidget {
  const _DailyGoalPicker({required this.current});

  final int current;

  static const _options = [10, 15, 20, 30];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final selected = _options.contains(current) ? current : 15;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Günlük hedef',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [
              for (final m in _options)
                ButtonSegment(value: m, label: Text('$m dk')),
            ],
            selected: {selected},
            onSelectionChanged: (s) {
              final user = ref.read(authStateProvider).value;
              if (user == null) return;
              ref
                  .read(userRepositoryProvider)
                  .saveMinutesPerDay(user.uid, s.first)
                  .catchError((_) {});
            },
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Yeni haftalık programın bu süreye göre hazırlanır.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

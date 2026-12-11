import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/tts_service.dart';
import 'auth_service.dart';

class ProfileAvatarButton extends ConsumerWidget {
  const ProfileAvatarButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;

    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: IconButton(
        tooltip: 'Profil',
        onPressed: () => _showProfileSheet(context, ref, user),
        icon: _UserAvatar(user: user, radius: 16),
      ),
    );
  }

  void _showProfileSheet(
    BuildContext context,
    WidgetRef ref,
    AuthUser? user,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final displayName = (user?.displayName?.trim().isNotEmpty ?? false)
            ? user!.displayName!
            : 'Kullanıcı';
        final email = user?.email;

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    _UserAvatar(user: user, radius: 24),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (email != null && email.isNotEmpty)
                            Text(
                              email,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Divider(height: 1),
                const SizedBox(height: 12),
                const _CoachVoicePicker(),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      context.push('/placement');
                    },
                    icon: const Icon(Icons.graphic_eq),
                    label: const Text('Diksiyon Analizini tekrarla'),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.of(sheetContext).pop();
                      await ref.read(authServiceProvider).signOut();
                    },
                    icon: const Icon(Icons.logout),
                    label: const Text('Çıkış yap'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _UserAvatar extends StatelessWidget {
  const _UserAvatar({required this.user, required this.radius});

  final AuthUser? user;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final photoUrl = user?.photoUrl;
    final hasPhoto = photoUrl != null && photoUrl.isNotEmpty;
    final initial = _initialFor(user);

    return CircleAvatar(
      radius: radius,
      backgroundImage: hasPhoto ? NetworkImage(photoUrl) : null,
      child: hasPhoto
          ? null
          : initial != null
              ? Text(initial)
              : Icon(Icons.person, size: radius * 1.1),
    );
  }

  String? _initialFor(AuthUser? user) {
    final source = (user?.displayName?.trim().isNotEmpty ?? false)
        ? user!.displayName!.trim()
        : (user?.email?.trim().isNotEmpty ?? false)
            ? user!.email!.trim()
            : null;
    if (source == null) return null;
    return source[0].toUpperCase();
  }
}


class _CoachVoicePicker extends ConsumerWidget {
  const _CoachVoicePicker();

  static const _sample =
      'Merhaba, ben diksiyon koçun. Birlikte sesini bir spiker gibi kullanmayı öğreneceğiz.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final voice = ref.watch(coachVoiceProvider);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Koç sesi (yapay zekâ)',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: SegmentedButton<CoachVoice>(
                segments: const [
                  ButtonSegment(
                    value: CoachVoice.kadin,
                    label: Text('Kadın'),
                    icon: Icon(Icons.face_3_outlined),
                  ),
                  ButtonSegment(
                    value: CoachVoice.erkek,
                    label: Text('Erkek'),
                    icon: Icon(Icons.face_outlined),
                  ),
                ],
                selected: {voice},
                onSelectionChanged: (selection) {
                  ref
                      .read(coachVoiceProvider.notifier)
                      .select(selection.first);
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Örnek dinle',
              icon: const Icon(Icons.volume_up),
              onPressed: () async {
                try {
                  await ref.read(ttsServiceProvider).speak(_sample);
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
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
            ),
          ],
        ),
      ],
    );
  }
}

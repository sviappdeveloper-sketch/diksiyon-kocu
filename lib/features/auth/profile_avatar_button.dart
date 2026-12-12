import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/tts_service.dart';
import 'account_service.dart';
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
        onPressed: () => context.push('/profil'),
        icon: UserAvatar(user: user, radius: 16),
      ),
    );
  }
}

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.user, required this.radius});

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

class CoachVoicePicker extends ConsumerWidget {
  const CoachVoicePicker({super.key});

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
                  ref.read(coachVoiceProvider.notifier).select(selection.first);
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

/// Asks for confirmation (and the password for e-mail accounts), then
/// deletes the account and all its data (App Store 5.1.1(v)).
Future<void> confirmAndDeleteAccount(
  BuildContext context,
  WidgetRef ref,
) async {
  final service = ref.read(accountServiceProvider);
  final needsPassword = service.currentProvider() == AccountProvider.password;
  final passwordController = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      return AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
        title: const Text('Hesabın silinsin mi?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Hesabın, seviye testin, puanların, raporların ve ders '
                'programın kalıcı olarak silinir. Cihazdaki ses kayıtların da '
                'temizlenir. Bu işlem geri alınamaz.',
              ),
              if (needsPassword) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Şifren',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 12),
                const Text(
                  'Güvenlik için giriş yaptığın hesapla kimliğini bir kez '
                  'daha doğrulaman istenecek.',
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Kalıcı olarak sil'),
          ),
        ],
      );
    },
  );
  final password = passwordController.text;
  passwordController.dispose();
  if (confirmed != true || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  BuildContext? progressContext;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (dialogContext) {
      progressContext = dialogContext;
      return const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 20),
              Expanded(child: Text('Hesabın siliniyor…')),
            ],
          ),
        ),
      );
    },
  );
  String message;
  try {
    await service.deleteAccount(password: needsPassword ? password : null);
    message = 'Hesabın ve tüm verilerin silindi.';
  } on AuthException catch (e) {
    message = e.message;
  } catch (_) {
    message = 'Hesap silinemedi. İnternet bağlantını kontrol edip tekrar dene.';
  }
  // The router may already have replaced the screen; close only our dialog.
  final dialogContext = progressContext;
  if (dialogContext != null && dialogContext.mounted) {
    Navigator.of(dialogContext).pop();
  }
  messenger.showSnackBar(SnackBar(content: Text(message)));
}

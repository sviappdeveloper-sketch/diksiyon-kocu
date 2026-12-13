import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/user_repository.dart';
import '../../core/notifications/motivation_notifications.dart';

Future<void> _enable(BuildContext context, WidgetRef ref) async {
  final ok = await ref
      .read(notificationSettingsProvider.notifier)
      .setEnabled(true);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        ok
            ? 'Motivasyon bildirimleri açıldı.'
            : 'Bildirim izni verilmedi. Telefon ayarlarından açabilirsin.',
      ),
    ),
  );
}

/// One-time opt-in on Bugün, shown once the program has started. The
/// system permission is asked only after the user taps "Aç".
class NotificationOptInCard extends ConsumerWidget {
  const NotificationOptInCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(notificationSettingsProvider);
    final hasPlan = ref.watch(planProvider).value != null;
    if (!hasPlan || settings.enabled || settings.prompted) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        color: theme.colorScheme.tertiaryContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.notifications_active_outlined,
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Koçun seni motive etsin mi?',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Gün içinde kısa, teşvik edici hatırlatmalar gönderelim. '
                'Sıklığını ve saatini profilinden değiştirebilirsin.',
                style: TextStyle(color: theme.colorScheme.onTertiaryContainer),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                children: [
                  TextButton(
                    onPressed: () => ref
                        .read(notificationSettingsProvider.notifier)
                        .dismissPrompt(),
                    child: const Text('Şimdi değil'),
                  ),
                  FilledButton(
                    onPressed: () => _enable(context, ref),
                    child: const Text('Aç'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Switch + frequency + hour, for the profile page.
class NotificationSettingsSection extends ConsumerWidget {
  const NotificationSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(notificationSettingsProvider);
    final notifier = ref.read(notificationSettingsProvider.notifier);
    final theme = Theme.of(context);
    final hourText = '${settings.hour.toString().padLeft(2, '0')}:00';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.notifications_outlined),
          title: const Text('Motivasyon bildirimleri'),
          subtitle: const Text('Pratik yapman için teşvik edici hatırlatmalar'),
          value: settings.enabled,
          onChanged: (value) async {
            if (value) {
              await _enable(context, ref);
            } else {
              await notifier.setEnabled(false);
            }
          },
        ),
        if (settings.enabled) ...[
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<NotificationFrequency>(
              showSelectedIcon: false,
              segments: [
                for (final f in NotificationFrequency.values)
                  ButtonSegment(value: f, label: Text(f.labelTr)),
              ],
              selected: {settings.frequency},
              onSelectionChanged: (s) => notifier.setFrequency(s.first),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: const Text('Akşam hatırlatma saati'),
            subtitle: Text(
              settings.hours
                  .map((h) => '${h.toString().padLeft(2, '0')}:00')
                  .join(' · '),
              style: theme.textTheme.bodySmall,
            ),
            trailing: Text(
              hourText,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: settings.hour, minute: 0),
                helpText: 'Hatırlatma saati',
                initialEntryMode: TimePickerEntryMode.dialOnly,
              );
              if (picked != null) await notifier.setHour(picked.hour);
            },
          ),
        ],
      ],
    );
  }
}

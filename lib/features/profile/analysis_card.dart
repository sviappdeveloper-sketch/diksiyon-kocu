import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/models/diagnosis_report.dart';
import '../../core/data/models/user_profile.dart';
import '../../core/data/user_repository.dart';
import '../onboarding/report_screen.dart' show severityColor;

/// "Son Diksiyon Analizin" card. On Bugün until the program starts, then
/// on the profile page.
class DiagnosisAnalysisCard extends ConsumerWidget {
  const DiagnosisAnalysisCard({super.key, required this.profile});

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
                  Flexible(
                    child: Text(
                      'Diksiyon Analizi',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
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
                onPressed: () => context.push('/seviye-testi'),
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
                    onPressed: () => context.push('/seviye-testi'),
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

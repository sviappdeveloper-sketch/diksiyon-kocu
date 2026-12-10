import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/curriculum_repository.dart';
import '../../core/data/level_calculator.dart';
import '../../core/data/models/curriculum.dart';

class PlacementResultScreen extends ConsumerWidget {
  const PlacementResultScreen({super.key, required this.summary});

  final PlacementSummary summary;

  Level _resolveLevel(Curriculum? curriculum) {
    if (curriculum != null) {
      for (final level in curriculum.levels) {
        if (level.id == summary.level) return level;
      }
    }
    return switch (summary.level) {
      2 => const Level(
          id: 2,
          name: 'Gelişen',
          minScore: 45,
          description:
              'Seslerin çoğu doğru; vurgu ve akıcılık üzerinde çalışma zamanı.',
        ),
      3 => const Level(
          id: 3,
          name: 'Orta',
          minScore: 60,
          description:
              'Anlaşılır ve düzgün konuşuyorsun; tonlama ve durakları güçlendiriyoruz.',
        ),
      4 => const Level(
          id: 4,
          name: 'İleri',
          minScore: 72,
          description:
              'Sunuma hazırsın; hız, kamera dili ve canlı yayın refleksleri.',
        ),
      5 => const Level(
          id: 5,
          name: 'Spiker',
          minScore: 84,
          description:
              'Haber bültenini profesyonel düzeyde sunabiliyorsun. Formunu koru.',
        ),
      _ => const Level(
          id: 1,
          name: 'Başlangıç',
          minScore: 0,
          description:
              'Temel nefes, ses ve telaffuz alışkanlıklarını kuruyorsun.',
        ),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final curriculum = ref.watch(curriculumProvider).value;
    final levelInfo = _resolveLevel(curriculum);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Seviye Testi Sonucu')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Chip(
                      label: Text('Seviye ${levelInfo.id}'),
                      backgroundColor: colorScheme.secondaryContainer,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      levelInfo.name,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Ortalama puan: ${summary.levelScore.round()} / 100',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      levelInfo.description,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (summary.strengths.isNotEmpty)
              _AreaCard(
                title: 'En Güçlü Alanların',
                icon: Icons.star_outline,
                iconColor: colorScheme.primary,
                keys: summary.strengths,
                averages: summary.scoreAverages,
              ),
            const SizedBox(height: 16),
            if (summary.weaknesses.isNotEmpty)
              _AreaCard(
                title: 'Öncelikli Gelişim Alanların',
                icon: Icons.trending_up,
                iconColor: colorScheme.secondary,
                keys: summary.weaknesses,
                averages: summary.scoreAverages,
              ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: () => context.go('/bugun'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Planımı oluştur'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AreaCard extends StatelessWidget {
  const _AreaCard({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.keys,
    required this.averages,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final List<String> keys;
  final Map<String, double> averages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: iconColor),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final key in keys)
                  Chip(
                    label: Text(
                      averages.containsKey(key)
                          ? '${LevelCalculator.labelForScoreKey(key)} (${averages[key]!.round()})'
                          : LevelCalculator.labelForScoreKey(key),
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

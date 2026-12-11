import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/curriculum_repository.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/models/diagnosis_report.dart';
import '../../core/data/user_repository.dart';

const _skillLabels = <String, String>{
  'telaffuz': 'Telaffuz',
  'vurgu': 'Vurgu',
  'tonlama': 'Tonlama',
  'durak': 'Durak',
  'hiz': 'Hız',
  'netlik': 'Netlik',
  'akicilik': 'Akıcılık',
};

Color severityColor(String severity) => switch (severity) {
      'yuksek' => const Color(0xFFC62828),
      'orta' => const Color(0xFFE0A100),
      _ => const Color(0xFF78909C),
    };

/// Diksiyon Raporu (ARCHITECTURE §5b).
class ReportScreen extends ConsumerWidget {
  const ReportScreen({super.key, required this.reportId});

  final String reportId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = ref.watch(reportProvider(reportId));
    final curriculum = ref.watch(curriculumProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Diksiyon Raporu')),
      body: reportAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(
          child: Text('Rapor yüklenemedi. Lütfen tekrar dene.'),
        ),
        data: (saved) {
          if (saved == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return _ReportBody(saved: saved, curriculum: curriculum);
        },
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.saved, required this.curriculum});

  final SavedReport saved;
  final Curriculum? curriculum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final report = saved.report;
    final level = curriculum?.levels
        .where((l) => l.id == saved.level)
        .firstOrNull;
    final modulesById = {
      for (final m in curriculum?.modules ?? const <CurriculumModule>[])
        m.id: m,
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _LevelHeader(
          average: saved.average,
          levelName: level?.name ?? 'Seviye ${saved.level}',
          levelDescription: level?.description,
        ),
        const SizedBox(height: 16),
        if (report != null) ...[
          Text(
            report.headline,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(report.summary, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 20),
        ] else
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Puanların kaydedildi ama ayrıntılı kusur raporu bu sefer '
                'hazırlanamadı. Analizi daha sonra tekrarlayabilirsin.',
              ),
            ),
          ),
        _SectionTitle('Becerilerin'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                for (final entry in _skillLabels.entries)
                  _SkillBar(
                    label: entry.value,
                    value: saved.scoreAverages[entry.key] ?? 0,
                  ),
              ],
            ),
          ),
        ),
        if (report != null && report.defects.isNotEmpty) ...[
          const SizedBox(height: 20),
          _SectionTitle('Kusurların'),
          for (final defect in report.defects) _DefectTile(defect: defect),
        ],
        if (report != null && report.strengths.isNotEmpty) ...[
          const SizedBox(height: 20),
          _SectionTitle('Güçlü yönlerin'),
          _BulletCard(
            items: report.strengths,
            icon: Icons.check_circle_outline,
            color: const Color(0xFF2E7D32),
          ),
        ],
        if (report != null && report.gaps.isNotEmpty) ...[
          const SizedBox(height: 20),
          _SectionTitle('Eksiklerin'),
          _BulletCard(
            items: report.gaps,
            icon: Icons.radio_button_unchecked,
            color: theme.colorScheme.primary,
          ),
        ],
        if (report != null && report.recommendedModuleIds.isNotEmpty) ...[
          const SizedBox(height: 20),
          _SectionTitle('Önerilen dersler'),
          for (final id in report.recommendedModuleIds)
            if (modulesById[id] != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.school_outlined),
                    title: Text(modulesById[id]!.title),
                    subtitle: Text(modulesById[id]!.summary),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/dersler/modul/$id'),
                  ),
                ),
              ),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () => context.go('/bugun?program=1'),
          icon: const Icon(Icons.event_note),
          label: const Text('Ders programımı oluştur'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => context.go('/bugun'),
          child: const Text('Ana sayfaya dön'),
        ),
      ],
    );
  }
}

class _LevelHeader extends StatelessWidget {
  const _LevelHeader({
    required this.average,
    required this.levelName,
    this.levelDescription,
  });

  final double average;
  final String levelName;
  final String? levelDescription;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF13315C), Color(0xFF0B2545)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 84,
            height: 84,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: (average / 100).clamp(0.0, 1.0),
                    strokeWidth: 8,
                    backgroundColor: Colors.white24,
                    color: const Color(0xFFF5C542),
                  ),
                ),
                Text(
                  average.round().toString(),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Seviyen',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: Colors.white70,
                  ),
                ),
                Text(
                  levelName,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: const Color(0xFFF5C542),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (levelDescription != null)
                  Text(
                    levelDescription!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white70,
                    ),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _SkillBar extends StatelessWidget {
  const _SkillBar({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = value >= 72
        ? const Color(0xFF2E7D32)
        : value >= 50
            ? const Color(0xFFE0A100)
            : const Color(0xFFC62828);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 76,
            child: Text(label, style: theme.textTheme.bodyMedium),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (value / 100).clamp(0.0, 1.0),
                minHeight: 10,
                color: color,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 30,
            child: Text(
              value.round().toString(),
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DefectTile extends StatelessWidget {
  const _DefectTile({required this.defect});

  final Defect defect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = severityColor(defect.severity);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _showDetails(context),
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: color, width: 5)),
            ),
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        defect.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${defect.categoryLabel} · ${defect.severityLabel} önem',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (defect.examples.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          defect.examples.first,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDetails(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  defect.title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Chip(
                  label: Text(
                    '${defect.categoryLabel} · ${defect.severityLabel} önem',
                  ),
                  side: BorderSide(color: severityColor(defect.severity)),
                ),
                const SizedBox(height: 12),
                Text(defect.explanation, style: theme.textTheme.bodyLarge),
                if (defect.examples.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Kayıtlarından örnekler',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final example in defect.examples)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $example'),
                    ),
                ],
                if (defect.drill.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.fitness_center,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            defect.drill,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BulletCard extends StatelessWidget {
  const _BulletCard({
    required this.items,
    required this.icon,
    required this.color,
  });

  final List<String> items;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            for (final item in items)
              ListTile(
                dense: true,
                leading: Icon(icon, color: color),
                title: Text(item),
              ),
          ],
        ),
      ),
    );
  }
}

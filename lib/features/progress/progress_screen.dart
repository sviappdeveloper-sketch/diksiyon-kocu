import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/models/training_plan.dart';
import '../../core/data/models/user_profile.dart';
import '../../core/data/user_repository.dart';
import '../auth/profile_avatar_button.dart';

const skillLabels = <String, String>{
  'telaffuz': 'Telaffuz',
  'vurgu': 'Vurgu',
  'tonlama': 'Tonlama',
  'durak': 'Durak',
  'hiz': 'Hız',
  'netlik': 'Netlik',
  'akicilik': 'Akıcılık',
};

/// Numbers behind the İlerleme tab, computed from recent sessions, the
/// profile and the program. Pure so it can be unit tested.
class ProgressStats {
  ProgressStats._({
    required this.recentAverage,
    required this.firstAnalysisAverage,
    required this.trend,
    required this.skillNow,
    required this.skillStart,
    required this.topWords,
    required this.last7Days,
    required this.practiceCount,
  });

  factory ProgressStats.compute({
    required List<SessionSummary> sessions,
    TrainingPlan? plan,
    DateTime? now,
  }) {
    final practice = sessions.where((s) => !s.isPlacement).toList();
    final placement = sessions.where((s) => s.isPlacement).toList();

    double? avg(Iterable<int> xs) =>
        xs.isEmpty ? null : xs.reduce((a, b) => a + b) / xs.length;

    Map<String, double> skillAvg(List<SessionSummary> list) {
      final out = <String, double>{};
      for (final key in skillLabels.keys) {
        final v = avg(
          list.map((s) => s.scores[key]).whereType<int>().where((x) => x > 0),
        );
        if (v != null) out[key] = v;
      }
      return out;
    }

    final recent = practice.take(10).toList();
    final wordCounts = <String, int>{};
    for (final s in sessions.take(30)) {
      for (final w in s.issueWords) {
        final key = w.toLowerCase();
        wordCounts[key] = (wordCounts[key] ?? 0) + 1;
      }
    }
    final topWords = wordCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final today = DateTime.tryParse(istanbulDateString(now)) ?? DateTime.now();
    final days = <({String date, int count})>[];
    for (var i = 6; i >= 0; i--) {
      final d = today.subtract(Duration(days: i));
      final key =
          '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
      final fromSessions = practice
          .where(
            (s) =>
                s.createdAt != null && istanbulDateString(s.createdAt) == key,
          )
          .length;
      final fromPlan = plan?.done[key]?.length ?? 0;
      days.add((date: key, count: math.max(fromSessions, fromPlan)));
    }

    return ProgressStats._(
      recentAverage: avg(recent.map((s) => s.overall)),
      firstAnalysisAverage: placement.isEmpty
          ? null
          : avg(placement.reversed.take(3).map((s) => s.overall)),
      trend: practice.take(20).toList().reversed.map((s) => s.overall).toList(),
      skillNow: skillAvg(
        recent.isNotEmpty ? recent : placement.take(3).toList(),
      ),
      skillStart: skillAvg(placement.reversed.take(3).toList()),
      topWords: topWords.take(10).map((e) => e.key).toList(),
      last7Days: days,
      practiceCount: practice.length,
    );
  }

  /// Average of the last 10 practice sessions.
  final double? recentAverage;

  /// Average of the first Diksiyon Analizi (placement) recordings.
  final double? firstAnalysisAverage;

  /// Oldest → newest overall scores (up to 20).
  final List<int> trend;
  final Map<String, double> skillNow;
  final Map<String, double> skillStart;
  final List<String> topWords;
  final List<({String date, int count})> last7Days;
  final int practiceCount;

  int get activeDaysThisWeek => last7Days.where((d) => d.count > 0).length;
}

class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionsAsync = ref.watch(recentSessionsProvider);
    final profile = ref.watch(currentUserProfileProvider).value;
    final plan = ref.watch(planProvider).value;

    return Scaffold(
      appBar: AppBar(
        title: const Text('İlerleme'),
        actions: const [ProfileAvatarButton()],
      ),
      body: sessionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'İlerlemen yüklenemedi. İnternet bağlantını kontrol et.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (sessions) {
          final stats = ProgressStats.compute(sessions: sessions, plan: plan);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              _SummaryGrid(stats: stats, profile: profile),
              const SizedBox(height: 16),
              _WeekCard(stats: stats, plan: plan),
              const SizedBox(height: 16),
              if (stats.practiceCount == 0)
                const _EmptyPracticeCard()
              else
                _TrendCard(stats: stats),
              if (stats.skillNow.isNotEmpty) ...[
                const SizedBox(height: 16),
                _SkillsCard(stats: stats),
              ],
              if (stats.topWords.isNotEmpty) ...[
                const SizedBox(height: 16),
                _WordsCard(words: stats.topWords),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.stats, required this.profile});

  final ProgressStats stats;
  final UserProfile? profile;

  @override
  Widget build(BuildContext context) {
    final recent = stats.recentAverage;
    final start = stats.firstAnalysisAverage;
    final delta = recent != null && start != null ? recent - start : null;
    final items = [
      (
        icon: Icons.local_fire_department,
        color: const Color(0xFFE8590C),
        value: '${profile?.streak ?? 0} gün',
        label: 'Çalışma serisi',
      ),
      (
        icon: Icons.speed,
        color: const Color(0xFF1C7ED6),
        value: recent == null
            ? (start == null ? '–' : '${start.round()}')
            : '${recent.round()}${delta == null ? '' : ' (${delta >= 0 ? '+' : ''}${delta.round()})'}',
        label: recent == null ? 'Analiz puanı' : 'Son ortalama',
      ),
      (
        icon: Icons.mic,
        color: const Color(0xFF2B8A3E),
        value: '${stats.practiceCount}',
        label: 'Değerlendirilen kayıt',
      ),
      (
        icon: Icons.task_alt,
        color: const Color(0xFF7048E8),
        value: '${profile?.completedLessons.length ?? 0}',
        label: 'Tamamlanan ders',
      ),
    ];
    // Two rows of equal-height cards. Height comes from the content, so the
    // cards grow with the phone's font size instead of overflowing a fixed
    // aspect ratio.
    return Column(
      children: [
        for (var r = 0; r < items.length; r += 2) ...[
          if (r > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _StatCard(item: items[r])),
                const SizedBox(width: 10),
                Expanded(child: _StatCard(item: items[r + 1])),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.item});

  final ({IconData icon, Color color, String value, String label}) item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(item.icon, color: item.color, size: 22),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                item.value,
                maxLines: 1,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              item.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.icon, this.text, {this.trailing});

  final IconData icon;
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, color: theme.colorScheme.primary, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              trailing!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.stats, required this.plan});

  final ProgressStats stats;
  final TrainingPlan? plan;

  static const _dayNames = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final maxCount = math.max(
      1,
      stats.last7Days.map((d) => d.count).fold(0, math.max),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CardTitle(
              Icons.calendar_month,
              'Son 7 gün',
              trailing: '${stats.activeDaysThisWeek}/7 gün aktif',
            ),
            const SizedBox(height: 14),
            // The bars take whatever height is left after the count and the
            // day name, so a larger font shrinks the bars instead of pushing
            // the labels out of the card.
            SizedBox(
              height: 84 + MediaQuery.textScalerOf(context).scale(40),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final d in stats.last7Days)
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (d.count > 0) ...[
                                  Text(
                                    '${d.count}',
                                    maxLines: 1,
                                    style: theme.textTheme.labelSmall,
                                  ),
                                  const SizedBox(height: 2),
                                ],
                                Flexible(
                                  child: FractionallySizedBox(
                                    heightFactor: d.count == 0
                                        ? null
                                        : 0.12 + 0.88 * d.count / maxCount,
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 400,
                                      ),
                                      width: 22,
                                      height: d.count == 0 ? 6 : null,
                                      decoration: BoxDecoration(
                                        color: d.count == 0
                                            ? colorScheme
                                                  .surfaceContainerHighest
                                            : colorScheme.primary,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _dayNames[(DateTime.parse(d.date).weekday - 1) % 7],
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (plan != null) ...[
              const SizedBox(height: 12),
              Text(
                'Ders programı: ${plan!.weekNumber}. hafta / 4',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (plan!.weekNumber / 4).clamp(0.0, 1.0),
                  minHeight: 8,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyPracticeCard extends StatelessWidget {
  const _EmptyPracticeCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(Icons.show_chart, size: 44, color: theme.colorScheme.primary),
            const SizedBox(height: 10),
            const Text(
              'Puan grafiğin ilk değerlendirilen kaydından sonra burada '
              'çizilecek.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => context.go('/bugun'),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Bugünün dersine git'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.stats});

  final ProgressStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CardTitle(
              Icons.show_chart,
              'Puan gelişimi',
              trailing: 'son ${stats.trend.length} kayıt',
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 150,
              width: double.infinity,
              child: CustomPaint(
                painter: _TrendPainter(
                  scores: stats.trend,
                  baseline: stats.firstAnalysisAverage,
                  line: theme.colorScheme.primary,
                  grid: theme.colorScheme.outlineVariant,
                  baselineColor: const Color(0xFFF08C00),
                  labelStyle: theme.textTheme.labelSmall!.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            if (stats.firstAnalysisAverage != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    width: 14,
                    height: 2,
                    color: const Color(0xFFF08C00),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'İlk analiz: ${stats.firstAnalysisAverage!.round()}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.scores,
    required this.baseline,
    required this.line,
    required this.grid,
    required this.baselineColor,
    required this.labelStyle,
  });

  final List<int> scores;
  final double? baseline;
  final Color line;
  final Color grid;
  final Color baselineColor;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 26.0;
    final w = size.width - left;
    final h = size.height;
    double y(num v) => h - (v.clamp(0, 100) / 100) * h;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final v in [0, 50, 100]) {
      canvas.drawLine(Offset(left, y(v)), Offset(size.width, y(v)), gridPaint);
      final tp = TextPainter(
        text: TextSpan(text: '$v', style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(0, (y(v) - tp.height / 2).clamp(0, h - tp.height)),
      );
    }

    if (baseline != null) {
      final p = Paint()
        ..color = baselineColor
        ..strokeWidth = 1.5;
      final by = y(baseline!);
      for (var x = left; x < size.width; x += 8) {
        canvas.drawLine(
          Offset(x, by),
          Offset(math.min(x + 4, size.width), by),
          p,
        );
      }
    }

    if (scores.isEmpty) return;
    final step = scores.length == 1 ? 0.0 : w / (scores.length - 1);
    final points = [
      for (var i = 0; i < scores.length; i++)
        Offset(left + (scores.length == 1 ? w / 2 : i * step), y(scores[i])),
    ];

    final fill = Path()..moveTo(points.first.dx, h);
    for (final p in points) {
      fill.lineTo(p.dx, p.dy);
    }
    fill
      ..lineTo(points.last.dx, h)
      ..close();
    canvas.drawPath(fill, Paint()..color = line.withValues(alpha: 0.12));

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
    final dot = Paint()..color = line;
    for (final p in points) {
      canvas.drawCircle(p, 3, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.scores != scores || old.baseline != baseline || old.line != line;
}

class _SkillsCard extends StatelessWidget {
  const _SkillsCard({required this.stats});

  final ProgressStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final entries = stats.skillNow.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _CardTitle(Icons.tune, 'Becerilerin'),
            const SizedBox(height: 4),
            Text(
              'En zayıftan en güçlüye. Parantez içi ilk analize göre fark.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            for (final e in entries) ...[
              Builder(
                builder: (context) {
                  final start = stats.skillStart[e.key];
                  final delta = start == null || stats.recentAverage == null
                      ? null
                      : e.value - start;
                  final color = e.value < 50
                      ? const Color(0xFFE03131)
                      : e.value < 70
                      ? const Color(0xFFF08C00)
                      : const Color(0xFF2B8A3E);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              skillLabels[e.key] ?? e.key,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${e.value.round()}'
                            '${delta == null || delta.round() == 0 ? '' : ' (${delta > 0 ? '+' : ''}${delta.round()})'}',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: delta != null && delta >= 1
                                  ? const Color(0xFF2B8A3E)
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (e.value / 100).clamp(0.0, 1.0),
                          minHeight: 8,
                          color: color,
                          backgroundColor: colorScheme.surfaceContainerHighest,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _WordsCard extends StatelessWidget {
  const _WordsCard({required this.words});

  final List<String> words;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _CardTitle(
              Icons.record_voice_over,
              'Sık zorlandığın kelimeler',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final w in words) Chip(label: Text(w))],
            ),
          ],
        ),
      ),
    );
  }
}

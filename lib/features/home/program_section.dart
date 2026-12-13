import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai/ai_service.dart';
import '../../core/data/curriculum_repository.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/models/training_plan.dart';
import '../../core/data/user_repository.dart';
import '../auth/auth_service.dart';

/// Builds (or extends) the ders programı and stores it in Firestore.
class ProgramBuilder {
  ProgramBuilder(this.ref);

  final WidgetRef ref;

  Future<void> build({bool nextWeek = false}) async {
    final user = ref.read(authStateProvider).value;
    final profile = ref.read(currentUserProfileProvider).value;
    if (user == null || profile == null) return;
    final repo = ref.read(userRepositoryProvider);
    final curriculum = await ref.read(curriculumProvider.future);
    final reportId = profile.lastReportId;
    final saved = reportId == null
        ? null
        : await ref.read(reportProvider(reportId).future);
    final current = await repo.getPlan(user.uid);
    final continuing = nextWeek && current != null && current.weekNumber < 4;
    final weekNumber = continuing ? current.weekNumber + 1 : 1;
    final levelName = curriculum.levels
            .where((l) => l.id == profile.level)
            .firstOrNull
            ?.name ??
        'Seviye ${profile.level}';

    final plan = await ref.read(planServiceProvider).buildPlan(
          uid: user.uid,
          level: profile.level,
          levelName: levelName,
          report: saved?.report,
          recentSessions: await repo.recentSessionsSummary(user.uid),
          minutesPerDay: profile.minutesPerDay,
          weekNumber: weekNumber,
          existingWeeks: continuing ? current.weeks : const [],
          curriculum: curriculum,
        );
    await repo.savePlan(
      user.uid,
      plan.copyWith(
        weekNumber: weekNumber,
        weekStartDate: istanbulDateString(),
        reportId: reportId,
      ),
    );
  }
}

/// "Bugünün dersi" + "Haftanın hedefi" + 4-week strip (§5c, issue #7).
class ProgramSection extends ConsumerStatefulWidget {
  const ProgramSection({super.key});

  @override
  ConsumerState<ProgramSection> createState() => _ProgramSectionState();
}

class _ProgramSectionState extends ConsumerState<ProgramSection> {
  bool _building = false;
  String? _error;
  bool _autoTriggered = false;

  Future<void> _build({bool nextWeek = false}) async {
    if (_building) return;
    setState(() {
      _building = true;
      _error = null;
    });
    try {
      await ProgramBuilder(ref).build(nextWeek: nextWeek);
    } catch (error, stackTrace) {
      developer.log(
        'Program build failed',
        name: 'ProgramSection',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        setState(() {
          _error = error is AiException
              ? error.message
              : 'Program hazırlanamadı. Lütfen tekrar dene.';
        });
      }
    } finally {
      if (mounted) setState(() => _building = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentUserProfileProvider).value;
    final planAsync = ref.watch(planProvider);
    final plan = planAsync.value;
    final curriculum = ref.watch(curriculumProvider).value;
    final theme = Theme.of(context);

    // Report screen sends the user here with ?program=1.
    final wantsProgram =
        GoRouterState.of(context).uri.queryParameters['program'] == '1';
    if (wantsProgram &&
        !_autoTriggered &&
        planAsync.hasValue &&
        profile?.lastReportId != null &&
        (plan == null || plan.reportId != profile!.lastReportId)) {
      _autoTriggered = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _build());
    }

    if (_building) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Ders programın raporuna göre hazırlanıyor…',
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (plan == null) {
      final hasReport = profile?.lastReportId != null;
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.event_note, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Ders programın',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                hasReport
                    ? 'Raporundaki kusurlara göre 4 haftalık programını oluştur.'
                    : 'Diksiyon Analizini yaptıktan sonra programın burada olacak.',
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              if (hasReport) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _build,
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Programımı oluştur'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final today = istanbulDateString();
    final dayIndex = plan.dayIndexFor(today);
    final weekOver = dayIndex > 7;
    final day = weekOver ? null : plan.dayFor(dayIndex);
    final doneToday = plan.done[today] ?? const <String>[];
    final reportChanged = profile?.lastReportId != null &&
        plan.reportId != profile!.lastReportId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reportChanged)
          Card(
            color: theme.colorScheme.tertiaryContainer,
            child: ListTile(
              leading: const Icon(Icons.update),
              title: const Text('Yeni raporun var'),
              subtitle: const Text('Programını yeni rapora göre güncelleyelim mi?'),
              trailing: TextButton(
                onPressed: _build,
                child: const Text('Güncelle'),
              ),
            ),
          ),
        if (reportChanged) const SizedBox(height: 12),
        _TodayCard(
          plan: plan,
          day: day,
          dayIndex: dayIndex,
          doneToday: doneToday,
          curriculum: curriculum,
          weekOver: weekOver,
          error: _error,
          onNextWeek: () => _build(nextWeek: true),
          onNewAnalysis: () => context.push('/seviye-testi'),
        ),
        const SizedBox(height: 16),
        _WeekStrip(plan: plan, curriculum: curriculum),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => _build(),
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Programı yenile'),
          ),
        ),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.plan,
    required this.day,
    required this.dayIndex,
    required this.doneToday,
    required this.curriculum,
    required this.weekOver,
    required this.error,
    required this.onNextWeek,
    required this.onNewAnalysis,
  });

  final TrainingPlan plan;
  final PlanDay? day;
  final int dayIndex;
  final List<String> doneToday;
  final Curriculum? curriculum;
  final bool weekOver;
  final String? error;
  final VoidCallback onNextWeek;
  final VoidCallback onNewAnalysis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (weekOver || day == null) {
      final programDone = plan.weekNumber >= 4;
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                programDone
                    ? '4 haftalık programını tamamladın! 🎉'
                    : '${plan.weekNumber}. hafta bitti',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                programDone
                    ? 'Gelişimini görmek için Diksiyon Analizini tekrarla.'
                    : 'Son çalışmalarına göre ${plan.weekNumber + 1}. haftanın planını hazırlayalım.',
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed: programDone ? onNewAnalysis : onNextWeek,
                child: Text(
                  programDone ? 'Analizi tekrarla' : 'Sonraki haftayı hazırla',
                ),
              ),
            ],
          ),
        ),
      );
    }

    final exercises = <(Exercise, String)>[];
    for (final id in day!.exerciseIds) {
      final ex = curriculum?.exerciseById(id);
      final lesson = curriculum?.lessonOfExercise(id);
      if (ex != null) exercises.add((ex, lesson?.title ?? ''));
    }
    final doneCount =
        exercises.where((e) => doneToday.contains(e.$1.id)).length;
    final allDone = exercises.isNotEmpty && doneCount == exercises.length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.today, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Bugünün dersi · ${plan.weekNumber}. hafta, $dayIndex. gün',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                Text('${day!.minutes} dk', style: theme.textTheme.labelLarge),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              day!.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (day!.note.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(day!.note, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 8),
            if (allDone)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Bugünün dersini tamamladın, tebrikler! 👏',
                  style: TextStyle(
                    color: Color(0xFF2E7D32),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            for (final (ex, lessonTitle) in exercises)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  doneToday.contains(ex.id)
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color: doneToday.contains(ex.id)
                      ? const Color(0xFF2E7D32)
                      : theme.colorScheme.outline,
                ),
                title: Text(lessonTitle.isEmpty ? ex.type.labelTr : lessonTitle),
                subtitle: Text(
                  '${ex.type.labelTr} · ${ex.instruction}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/exercise/${ex.id}'),
              ),
            if (exercises.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text('Bugün dinlenme günü. Yarın devam!'),
              ),
          ],
        ),
      ),
    );
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.plan, required this.curriculum});

  final TrainingPlan plan;
  final Curriculum? curriculum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Haftanın hedefi',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              plan.weekGoal,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (final week in plan.weeks)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _showWeek(context, week),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 6,
                        ),
                        decoration: BoxDecoration(
                          color: week.week == plan.weekNumber
                              ? const Color(0xFF0B2545)
                              : week.week < plan.weekNumber
                                  ? theme.colorScheme.secondaryContainer
                                  : theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${week.week}. hafta',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: week.week == plan.weekNumber
                                    ? const Color(0xFFF5C542)
                                    : null,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              week.theme,
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: week.week == plan.weekNumber
                                    ? Colors.white
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showWeek(BuildContext context, ProgramWeek week) {
    final modules = week.moduleIds
        .map((id) => curriculum?.moduleById(id))
        .whereType<CurriculumModule>()
        .toList();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      // Long week descriptions overflowed small screens (37 px); the sheet
      // may now grow up to 85% of the screen and scrolls inside.
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${week.week}. hafta: ${week.theme}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(week.goal, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 12),
                for (final m in modules)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.school_outlined),
                    title: Text(m.title),
                    subtitle: Text(m.summary),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push('/dersler/modul/${m.id}');
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

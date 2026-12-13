import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/curriculum_repository.dart';
import '../../core/data/models/curriculum.dart';
import '../../core/data/user_repository.dart';
import 'lesson_completion.dart';
import 'lesson_icons.dart';

class LessonScreen extends ConsumerWidget {
  const LessonScreen({super.key, required this.lessonId});

  final String lessonId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final curriculumAsync = ref.watch(curriculumProvider);

    return curriculumAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => Scaffold(
        appBar: AppBar(title: const Text('Ders')),
        body: const Center(child: Text('Ders içeriği yüklenemedi.')),
      ),
      data: (curriculum) {
        final lesson = curriculum.lessonById(lessonId);
        if (lesson == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Ders')),
            body: const Center(child: Text('Ders bulunamadı.')),
          );
        }

        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        final paragraphs = lesson.theoryParagraphs;

        final completedOn = ref
            .watch(currentUserProfileProvider)
            .value
            ?.completedLessons[lesson.id];

        return Scaffold(
          appBar: AppBar(title: Text(lesson.title)),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: completedOn != null
                  ? OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: () => completeLesson(context, ref, lesson),
                      icon: Icon(Icons.task_alt, color: colorScheme.primary),
                      label: const Text('Tamamlandı · tekrar işaretle'),
                    )
                  : FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: () async {
                        final ok = await completeLesson(context, ref, lesson);
                        if (ok && context.mounted && context.canPop()) {
                          context.pop();
                        }
                      },
                      icon: const Icon(Icons.task_alt),
                      label: const Text('Dersi tamamla'),
                    ),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Konu Anlatımı',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < paragraphs.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                Text(
                  paragraphs[i],
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                ),
              ],
              if (lesson.tips.isNotEmpty) ...[
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.lightbulb_outline,
                            color: colorScheme.onSecondaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'İpuçları',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < lesson.tips.length; i++) ...[
                        if (i > 0) const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '• ',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSecondaryContainer,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                lesson.tips[i],
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colorScheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Text(
                'Alıştırmalar',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < lesson.exercises.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _ExerciseTile(
                  exercise: lesson.exercises[i],
                  onTap: () =>
                      context.push('/exercise/${lesson.exercises[i].id}'),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ExerciseTile extends StatelessWidget {
  const _ExerciseTile({
    required this.exercise,
    required this.onTap,
  });

  final Exercise exercise;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 8,
        ),
        leading: CircleAvatar(
          backgroundColor: colorScheme.primaryContainer,
          foregroundColor: colorScheme.onPrimaryContainer,
          child: Icon(exerciseTypeIcon(exercise.type)),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                exercise.type.labelTr,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (exercise.durationSec != null) ...[
              const SizedBox(width: 8),
              Text(
                '• ${exercise.durationSec} sn',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            exercise.instruction,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

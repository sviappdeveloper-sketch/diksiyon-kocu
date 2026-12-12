import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/curriculum_repository.dart';
import '../../core/data/user_repository.dart';
import 'lesson_icons.dart';

class ModuleLessonsScreen extends ConsumerWidget {
  const ModuleLessonsScreen({super.key, required this.moduleId});

  final String moduleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final curriculumAsync = ref.watch(curriculumProvider);

    return curriculumAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => Scaffold(
        appBar: AppBar(title: const Text('Modül')),
        body: const Center(child: Text('Modül içeriği yüklenemedi.')),
      ),
      data: (curriculum) {
        final module = curriculum.moduleById(moduleId);
        if (module == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Modül')),
            body: const Center(child: Text('Modül bulunamadı.')),
          );
        }

        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        final completed =
            ref.watch(currentUserProfileProvider).value?.completedLessons ??
            const <String, String>{};

        return Scaffold(
          appBar: AppBar(title: Text(module.title)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(
                      moduleIconFromName(module.icon),
                      size: 32,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        module.summary,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < module.lessons.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: colorScheme.primaryContainer,
                      foregroundColor: colorScheme.onPrimaryContainer,
                      child: Text('${i + 1}'),
                    ),
                    title: Text(
                      module.lessons[i].title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${module.lessons[i].exercises.length} alıştırma',
                    ),
                    trailing: completed.containsKey(module.lessons[i].id)
                        ? Icon(Icons.task_alt, color: colorScheme.primary)
                        : const Icon(Icons.chevron_right),
                    onTap: () =>
                        context.push('/dersler/ders/${module.lessons[i].id}'),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

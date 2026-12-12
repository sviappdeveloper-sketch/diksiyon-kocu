import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/models/curriculum.dart';
import '../../core/data/user_repository.dart';
import '../auth/auth_service.dart';

/// Records the lesson as finished (and ticks its exercises in today's
/// program). Returns true on success.
Future<bool> completeLesson(
  BuildContext context,
  WidgetRef ref,
  Lesson lesson,
) async {
  final user = ref.read(authStateProvider).value;
  final messenger = ScaffoldMessenger.of(context);
  if (user == null) return false;
  try {
    await ref
        .read(userRepositoryProvider)
        .completeLesson(
          user.uid,
          lesson.id,
          exerciseIds: [for (final e in lesson.exercises) e.id],
        );
    messenger.showSnackBar(
      SnackBar(content: Text('“${lesson.title}” tamamlandı. Tebrikler! 🎉')),
    );
    return true;
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Kaydedilemedi. İnternet bağlantını kontrol et.'),
      ),
    );
    return false;
  }
}

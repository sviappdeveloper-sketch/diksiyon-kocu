import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/curriculum.dart';

class CurriculumRepository {
  CurriculumRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const String assetPath = 'assets/content/curriculum.json';

  final AssetBundle _bundle;
  Curriculum? _cached;

  Future<Curriculum> load() async {
    if (_cached != null) return _cached!;

    final raw = await _bundle.loadString(assetPath);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final curriculum = Curriculum.fromJson(decoded);
    _cached = curriculum;
    return curriculum;
  }

  Future<CurriculumModule?> moduleById(String id) async {
    final curriculum = await load();
    return curriculum.moduleById(id);
  }

  Future<Lesson?> lessonById(String id) async {
    final curriculum = await load();
    return curriculum.lessonById(id);
  }

  Future<Exercise?> exerciseById(String id) async {
    final curriculum = await load();
    return curriculum.exerciseById(id);
  }

  Future<Lesson?> lessonOfExercise(String exerciseId) async {
    final curriculum = await load();
    return curriculum.lessonOfExercise(exerciseId);
  }

  Future<String> catalogForPrompt() async {
    final curriculum = await load();
    return curriculum.catalogForPrompt();
  }
}

final curriculumRepositoryProvider = Provider<CurriculumRepository>((ref) {
  return CurriculumRepository();
});

final curriculumProvider = FutureProvider<Curriculum>((ref) {
  return ref.watch(curriculumRepositoryProvider).load();
});

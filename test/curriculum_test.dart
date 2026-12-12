import 'dart:convert';
import 'dart:io';

import 'package:diksiyon_kocu/core/data/curriculum_repository.dart';
import 'package:diksiyon_kocu/core/data/models/curriculum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FileAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final bytes = await File(key).readAsBytes();
    return ByteData.sublistView(bytes);
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) {
    return File(key).readAsString();
  }
}

void main() {
  group('Curriculum JSON parsing and integrity', () {
    late Curriculum curriculum;
    late CurriculumRepository repository;

    setUpAll(() async {
      repository = CurriculumRepository(bundle: _FileAssetBundle());
      curriculum = await repository.load();
    });

    test('parses version, 5 levels, 11 modules, and 3 placement items', () {
      expect(curriculum.version, 1);
      expect(curriculum.levels, hasLength(5));
      expect(curriculum.modules, hasLength(11));
      expect(curriculum.placementTest, hasLength(3));

      expect(curriculum.levels.first.name, 'Başlangıç');
      expect(curriculum.levels.last.name, 'Spiker');
    });

    test(
      'every module has at least 1 lesson and every lesson has exercises',
      () {
        for (final module in curriculum.modules) {
          expect(
            module.lessons,
            isNotEmpty,
            reason: 'Module ${module.id} must have >= 1 lesson',
          );
          for (final lesson in module.lessons) {
            expect(
              lesson.exercises,
              isNotEmpty,
              reason: 'Lesson ${lesson.id} must have >= 1 exercise',
            );
            expect(lesson.theoryParagraphs, isNotEmpty);
          }
        }
      },
    );

    test('all exercise ids across modules and placementTest are unique', () {
      final seen = <String>{};
      for (final module in curriculum.modules) {
        for (final lesson in module.lessons) {
          for (final exercise in lesson.exercises) {
            expect(
              seen.add(exercise.id),
              isTrue,
              reason: 'Duplicate exercise id: ${exercise.id}',
            );
          }
        }
      }
      for (final exercise in curriculum.placementTest) {
        expect(
          seen.add(exercise.id),
          isTrue,
          reason: 'Duplicate placement exercise id: ${exercise.id}',
        );
      }
      expect(seen.length, greaterThanOrEqualTo(30));
    });

    test('repository lookup helpers and catalogForPrompt work', () async {
      final exercise = await repository.exerciseById('nefes-1-a');
      expect(exercise, isNotNull);
      expect(exercise!.type, ExerciseType.breath);
      expect(exercise.durationSec, 90);

      final placement = await repository.exerciseById('pt-anlati');
      expect(placement, isNotNull);
      expect(placement!.type, ExerciseType.read);

      final lesson = await repository.lessonById('nefes-1');
      expect(lesson, isNotNull);
      expect(lesson!.title, 'Diyafram Nefesi');

      final parentLesson = await repository.lessonOfExercise('nefes-1-c');
      expect(parentLesson?.id, 'nefes-1');
      expect(await repository.lessonOfExercise('pt-anlati'), isNull);

      final catalog = await repository.catalogForPrompt();
      for (final module in curriculum.modules) {
        expect(catalog, contains('[${module.id}]'));
        expect(catalog, contains('minLevel: ${module.minLevel}'));
        for (final modLesson in module.lessons) {
          expect(catalog, contains(modLesson.id));
          for (final ex in modLesson.exercises) {
            expect(catalog, contains('${ex.id}:${ex.type.name}'));
          }
        }
      }

      // Raw JSON sanity check to ensure we read the real asset file.
      final raw = jsonDecode(
        await File(CurriculumRepository.assetPath).readAsString(),
      ) as Map<String, dynamic>;
      expect((raw['modules'] as List).length, 11);
    });
  });
}
